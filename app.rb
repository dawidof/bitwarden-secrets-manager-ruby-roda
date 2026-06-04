require "roda"
require "cgi"
require "fileutils"
require_relative "lib/crypto"
require_relative "lib/storage"
require_relative "lib/bitwarden_client"

class App < Roda
  plugin :render, engine: "erb", layout: false
  plugin :public

  route do |r|
    r.public

    @flash = {}
    @flash = session[:flash] if session[:flash]
    session[:flash] = nil

    r.root do
      r.redirect "/unlock"
    end

    r.get "setup" do
      storage = Storage.new
      if storage.master_password_set?
        r.redirect "/unlock"
      end
      view "setup"
    end

    r.post "setup" do
      storage = Storage.new
      if storage.master_password_set?
        r.redirect "/unlock"
      end

      password = r.params["password"]
      confirm = r.params["confirm"]

      if !password || password.length < 6
        @flash[:error] = "Password must be at least 6 characters"
        view "setup"
      elsif password != confirm
        @flash[:error] = "Passwords do not match"
        view "setup"
      else
        storage.set_master_password(password)
        session[:master_key] = hex_encode(storage.master_key(password))
        r.redirect "/profiles?success=" + CGI.escape("Vault created. Add a profile to get started.")
      end
    end

    r.get "unlock" do
      storage = Storage.new
      unless storage.master_password_set?
        r.redirect "/setup"
      end
      session.delete(:master_key)
      session.delete(:access_token)
      session.delete(:organization_id)
      view "unlock"
    end

    r.post "unlock" do
      storage = Storage.new
      password = r.params["password"]

      if password && storage.verify_master_password(password)
        session[:master_key] = hex_encode(storage.master_key(password))
        r.redirect "/profiles"
      else
        @flash[:error] = "Incorrect password"
        view "unlock"
      end
    end

    r.get "lock" do
      session.delete(:master_key)
      session.delete(:access_token)
      session.delete(:organization_id)
      session.clear
      r.redirect "/unlock"
    end

    r.get "reset" do
      storage = Storage.new
      if storage.master_password_set?
        @has_data = true
        view "reset"
      else
        r.redirect "/setup"
      end
    end

    r.post "reset" do
      FileUtils.rm_f(Storage::DB_PATH)
      session.clear
      r.redirect "/setup?success=" + CGI.escape("All data has been deleted")
    end

    r.on "profiles" do
      check_vault_unlocked(r)

      r.get do
        storage = Storage.new
        key = decode_key
        $stderr.puts "[DEBUG] session master_key hex: #{session[:master_key]&.slice(0, 16)}..."
        $stderr.puts "[DEBUG] decode_key bytes: #{key&.bytesize}B"
        $stderr.puts "[DEBUG] DB profile count: #{storage.instance_variable_get(:@db).get_first_value('SELECT COUNT(*) FROM profiles')}"
        @profiles = storage.list_profiles(key)
        $stderr.puts "[DEBUG] list_profiles returned: #{@profiles.length} profiles"
        view "profiles"
      end

      r.post "add" do
        storage = Storage.new
        name = r.params["name"]
        access_token = r.params["access_token"]
        organization_id = r.params["organization_id"]

        begin
          $stderr.puts "[DEBUG] add_profile: name=#{name}, key_bytes=#{decode_key&.bytesize}B"
          storage.add_profile(name, access_token, organization_id, decode_key)
          $stderr.puts "[DEBUG] add_profile: success"
          session[:flash] = { success: "Profile '#{name}' saved" }
        rescue => e
          session[:flash] = { error: e.message }
        end
        r.redirect "/profiles"
      end

      r.on Integer do |id|
        r.post "use" do
          storage = Storage.new
          creds = storage.unlock_profile(id, decode_key)
          if creds
            session[:access_token] = creds[:access_token]
            session[:organization_id] = creds[:organization_id]
            r.redirect "/secrets"
          else
            r.redirect "/profiles?error=" + CGI.escape("Failed to unlock profile")
          end
        end

        r.post "delete" do
          storage = Storage.new
          storage.delete_profile(id)
          session[:flash] = { success: "Profile deleted" }
          r.redirect "/profiles"
        end
      end
    end

    r.get "logout" do
      session.delete(:access_token)
      session.delete(:organization_id)
      r.redirect "/profiles"
    end

    r.on "secrets" do
      check_login(r)

      r.post "update" do
        begin
          client = get_client
          updates = r.params["secrets"] || {}
          secret_ids = updates.keys
          secrets_lookup = client.get_secrets_batch(secret_ids).each_with_object({}) { |s, h| h[s["id"]] = s }
          updates.each do |id, data|
            secret = secrets_lookup[id]
            key = data["key"] || secret["key"]
            value = data["value"] || secret["value"]
            note = data["note"] || secret["note"]
            project_ids = data["project_ids"] && !data["project_ids"].empty? ? [data["project_ids"]] : []
            client.update_secret(id, key, value, note, project_ids)
          end
          project_param = r.params["project_id"] ? "&project_id=#{CGI.escape(r.params["project_id"])}" : ""
          r.redirect "/secrets?success=" + CGI.escape("Secrets updated successfully") + project_param
        rescue => e
          r.redirect "/secrets?error=" + CGI.escape("Failed to update secrets: #{e.message}")
        end
      end

      r.post "create" do
        begin
          client = get_client
          key = r.params["key"]
          value = r.params["value"]
          note = r.params["note"]
          project_ids = r.params["project_ids"] && !r.params["project_ids"].empty? ? [r.params["project_ids"]] : []
          client.create_secret(key, value, note, project_ids)
          project_param = r.params["filter_project_id"] ? "&project_id=#{CGI.escape(r.params["filter_project_id"])}" : ""
          r.redirect "/secrets?success=" + CGI.escape("Secret created successfully") + project_param
        rescue => e
          r.redirect "/secrets?error=" + CGI.escape("Failed to create secret: #{e.message}")
        end
      end

      r.on String do |secret_id|
        r.get do
          begin
            client = get_client
            @secret = client.get_secret(secret_id)
            @projects = client.list_projects
            if success = r.params["success"]
              @flash[:success] = CGI.unescape(success)
            end
            if error = r.params["error"]
              @flash[:error] = CGI.unescape(error)
            end
            view "edit_secret"
          rescue => e
            r.redirect "/secrets?error=" + CGI.escape("Failed to load secret: #{e.message}")
          end
        end

        r.post "update" do
          begin
            client = get_client
            secret = client.get_secret(secret_id)
            key = r.params["key"] || secret["key"]
            value = r.params["value"] || secret["value"]
            note = r.params["note"] || secret["note"]
            project_ids = r.params["project_ids"] && !r.params["project_ids"].empty? ? [r.params["project_ids"]] : []
            client.update_secret(secret_id, key, value, note, project_ids)
            r.redirect "/secrets?success=" + CGI.escape("Secret updated successfully")
          rescue => e
            r.redirect "/secrets/#{secret_id}?error=" + CGI.escape("Failed to update secret: #{e.message}")
          end
        end

        r.post "delete" do
          begin
            client = get_client
            client.delete_secret(secret_id)
            r.redirect "/secrets?success=" + CGI.escape("Secret deleted successfully")
          rescue => e
            r.redirect "/secrets?error=" + CGI.escape("Failed to delete secret: #{e.message}")
          end
        end
      end

      r.get do
        if success = r.params["success"]
          @flash[:success] = CGI.unescape(success)
        end
        if error = r.params["error"]
          @flash[:error] = CGI.unescape(error)
        end
        begin
          client = get_client
          all_secrets = client.sync_secrets || begin
            secret_list = client.list_secrets
            client.get_secrets_batch(secret_list.map { |s| s["id"] })
          end

          @selected_project_id = r.params["project_id"]
          if @selected_project_id && !@selected_project_id.empty?
            @secrets = all_secrets.select { |s| (s["projectId"] || "") == @selected_project_id }
          else
            @secrets = all_secrets
          end

          @projects = client.list_projects
          view "secrets"
        rescue => e
          r.redirect "/?error=" + CGI.escape("Failed to load secrets: #{e.message}")
        end
      end
    end

    r.post "duplicates/delete" do
      check_login(r)
      begin
        client = get_client
        project_id = r.params["project_id"]

        if !project_id
          r.redirect "/secrets?error=" + CGI.escape("Project ID is required")
        end

        all_secrets = client.sync_secrets || begin
          secret_list = client.list_secrets
          client.get_secrets_batch(secret_list.map { |s| s["id"] })
        end
        project_secrets = all_secrets.select { |s| s["projectId"] == project_id }

        seen_keys = {}
        duplicates = []
        project_secrets.each do |secret|
          key = secret["key"]
          if seen_keys[key]
            duplicates << secret["id"]
          else
            seen_keys[key] = secret["id"]
          end
        end

        if duplicates.empty?
          r.redirect "/secrets?success=" + CGI.escape("No duplicates found in this project")
        end

        deleted_count = 0
        duplicates.each_with_index do |secret_id, index|
          client.delete_secret(secret_id)
          deleted_count += 1
          sleep(1.5) if index < duplicates.length - 1
        end

        r.redirect "/secrets?success=" + CGI.escape("Deleted #{deleted_count} duplicate secrets")
      rescue => e
        r.redirect "/secrets?error=" + CGI.escape("Failed to delete duplicates: #{e.message}")
      end
    end

    r.get "compare" do
      check_login(r)
      begin
        client = get_client
        all_secrets = client.sync_secrets || begin
          secret_list = client.list_secrets
          client.get_secrets_batch(secret_list.map { |s| s["id"] })
        end
        @projects = client.list_projects

        @secrets_by_project = {}
        @projects.each do |project|
          project_id = project["id"]
          project_secrets = all_secrets.select { |s| s["projectId"] == project_id }
          @secrets_by_project[project_id] = {
            "name" => project["name"],
            "keys" => project_secrets.map { |s| s["key"] }.sort
          }
        end

        unassigned_secrets = all_secrets.select { |s| s["projectId"].nil? || s["projectId"].empty? }
        if unassigned_secrets.any?
          @secrets_by_project["unassigned"] = {
            "name" => "Unassigned",
            "keys" => unassigned_secrets.map { |s| s["key"] }.sort
          }
        end

        @all_keys = all_secrets.map { |s| s["key"] }.uniq.sort

        view "compare"
      rescue => e
        r.redirect "/?error=" + CGI.escape("Failed to compare projects: #{e.message}")
      end
    end

    r.get "projects" do
      check_login(r)
      begin
        client = get_client
        @projects = client.list_projects
        if success = r.params["success"]
          @flash[:success] = CGI.unescape(success)
        end
        if error = r.params["error"]
          @flash[:error] = CGI.unescape(error)
        end
        view "projects"
      rescue => e
        r.redirect "/?error=" + CGI.escape("Failed to load projects: #{e.message}")
      end
    end

    r.post "projects/copy" do
      check_login(r)
      begin
        client = get_client
        source_project_id = r.params["source_project_id"]
        destination_project_id = r.params["destination_project_id"]

        if !source_project_id || !destination_project_id
          r.redirect "/projects?error=" + CGI.escape("Source and destination projects are required")
        end

        if source_project_id == destination_project_id
          r.redirect "/projects?error=" + CGI.escape("Source and destination projects must be different")
        end

        all_secrets = client.sync_secrets || begin
          secret_list = client.list_secrets
          client.get_secrets_batch(secret_list.map { |s| s["id"] })
        end
        source_secrets = all_secrets.select { |s| s["projectId"] == source_project_id }
        dest_secrets = all_secrets.select { |s| s["projectId"] == destination_project_id }

        existing_keys = dest_secrets.map { |s| s["key"] }.to_set

        copied_count = 0
        skipped_count = 0
        source_secrets.each do |secret|
          if existing_keys.include?(secret["key"])
            skipped_count += 1
          else
            client.create_secret(secret["key"], secret["value"], secret["note"], [destination_project_id])
            copied_count += 1
          end
          sleep(1.5) if (copied_count + skipped_count) < source_secrets.length
        end

        source_project = client.list_projects.find { |p| p["id"] == source_project_id }
        dest_project = client.list_projects.find { |p| p["id"] == destination_project_id }
        source_name = source_project ? source_project["name"] : "Unknown"
        dest_name = dest_project ? dest_project["name"] : "Unknown"

        message = "Copied #{copied_count} secrets from '#{source_name}' to '#{dest_name}'"
        message += " (#{skipped_count} already existed)" if skipped_count > 0
        r.redirect "/projects?success=" + CGI.escape(message)
      rescue => e
        r.redirect "/projects?error=" + CGI.escape("Failed to copy project: #{e.message}")
      end
    end

    session[:flash] = @flash if @flash.any?
  end

  private

  def storage
    @_storage ||= Storage.new
  end

  def hex_encode(bytes)
    bytes.unpack1("H*")
  end

  def decode_key
    [session[:master_key]].pack("H*") if session[:master_key]
  end

  def check_vault_unlocked(r)
    unless session[:master_key]
      r.redirect "/unlock"
    end
  end

  def check_login(r)
    unless session[:access_token] && session[:organization_id]
      r.redirect "/profiles?error=" + CGI.escape("Please select a profile first")
    end
  end

  def get_client
    BitwardenClient.for(access_token: session[:access_token], organization_id: session[:organization_id])
  end
end
