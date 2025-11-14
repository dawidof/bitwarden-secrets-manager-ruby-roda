require "roda"
require "cgi"
require_relative "lib/bitwarden_client"

class App < Roda
  plugin :render, engine: "erb", layout: false
  plugin :public

  route do |r|
    r.public

    @flash = {}

    r.root do
      if error = r.params["error"]
        @flash[:error] = CGI.unescape(error)
      end
      if success = r.params["success"]
        @flash[:success] = CGI.unescape(success)
      end
      if session[:access_token] && session[:organization_id]
        r.redirect "/secrets"
      else
        view "login"
      end
    end

    r.post "login" do
      access_token = r.params["access_token"]
      organization_id = r.params["organization_id"]
      if access_token && organization_id
        begin
          client = BitwardenClient.new(access_token: access_token, organization_id: organization_id)
          session[:access_token] = access_token
          session[:organization_id] = organization_id
          r.redirect "/secrets?success=" + CGI.escape("Logged in successfully")
        rescue => e
          @flash[:error] = "Login failed: #{e.message}"
          view "login"
        end
      else
        @flash[:error] = "Access token and organization ID are required"
        view "login"
      end
    end

    r.get "logout" do
      session.clear
      r.redirect "/?success=" + CGI.escape("Logged out")
    end

    # Route handler for secrets
    r.on "secrets" do
      # Handle named routes first (update, create) - these must come before String matcher
      r.post "update" do
        check_login(r)
        begin
          client = get_client
          updates = r.params["secrets"] || {}
          updates.each do |id, data|
            secret = client.get_secret(id)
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
        check_login(r)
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

      # Single secret edit routes (dynamic UUID parameter)
      r.on String do |secret_id|
        r.get do
          check_login(r)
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
          check_login(r)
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
          check_login(r)
          begin
            client = get_client
            client.delete_secret(secret_id)
            r.redirect "/secrets?success=" + CGI.escape("Secret deleted successfully")
          rescue => e
            r.redirect "/secrets?error=" + CGI.escape("Failed to delete secret: #{e.message}")
          end
        end
      end

      # List all secrets (must come after named routes)
      r.get do
        check_login(r)
        if success = r.params["success"]
          @flash[:success] = CGI.unescape(success)
        end
        if error = r.params["error"]
          @flash[:error] = CGI.unescape(error)
        end
        begin
          client = get_client
          secret_list = client.list_secrets
          # Get full details for each secret (list only returns id, key, organizationId)
          all_secrets = secret_list.map { |s| client.get_secret(s["id"]) }
          
          # Filter by project if project_id parameter is provided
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
        
        # Get all secrets in the project
        all_secrets = client.list_secrets.map { |s| client.get_secret(s["id"]) }
        project_secrets = all_secrets.select { |s| s["projectId"] == project_id }
        
        # Find duplicates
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
        
        # Delete duplicates with rate limiting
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
        secret_list = client.list_secrets
        all_secrets = secret_list.map { |s| client.get_secret(s["id"]) }
        @projects = client.list_projects
        
        # Group secrets by project
        @secrets_by_project = {}
        @projects.each do |project|
          project_id = project["id"]
          project_secrets = all_secrets.select { |s| s["projectId"] == project_id }
          @secrets_by_project[project_id] = {
            "name" => project["name"],
            "keys" => project_secrets.map { |s| s["key"] }.sort
          }
        end
        
        # Find secrets not in any project
        unassigned_secrets = all_secrets.select { |s| s["projectId"].nil? || s["projectId"].empty? }
        if unassigned_secrets.any?
          @secrets_by_project["unassigned"] = {
            "name" => "Unassigned",
            "keys" => unassigned_secrets.map { |s| s["key"] }.sort
          }
        end
        
        # Collect all unique keys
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
        
        # Get all secrets from source and destination projects
        all_secrets = client.list_secrets.map { |s| client.get_secret(s["id"]) }
        source_secrets = all_secrets.select { |s| s["projectId"] == source_project_id }
        dest_secrets = all_secrets.select { |s| s["projectId"] == destination_project_id }
        
        # Get set of existing keys in destination
        existing_keys = dest_secrets.map { |s| s["key"] }.to_set
        
        # Copy each secret to the destination project, skipping duplicates
        copied_count = 0
        skipped_count = 0
        source_secrets.each do |secret|
          if existing_keys.include?(secret["key"])
            skipped_count += 1
          else
            client.create_secret(secret["key"], secret["value"], secret["note"], [destination_project_id])
            copied_count += 1
          end
          # Add delay between requests to avoid rate limiting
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

    # Set flash for next request
    session[:flash] = @flash if @flash.any?
  end

  private

  def check_login(r)
    unless session[:access_token] && session[:organization_id]
      r.redirect "/?error=" + CGI.escape("Please login first")
    end
  end

  def get_client
    BitwardenClient.new(access_token: session[:access_token], organization_id: session[:organization_id])
  end
end
