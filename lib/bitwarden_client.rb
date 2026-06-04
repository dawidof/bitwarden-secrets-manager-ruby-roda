# lib/bitwarden_client.rb
require "json"
require "bitwarden-sdk-secrets"

class BitwardenClient
  def self.for(access_token:, organization_id:, api_url: "https://vault.bitwarden.eu/api", identity_url: "https://vault.bitwarden.eu/identity")
    key = [access_token, organization_id, api_url, identity_url]
    Thread.current[:bw_clients] ||= {}
    Thread.current[:bw_clients][key] ||= new(access_token: access_token, organization_id: organization_id, api_url: api_url, identity_url: identity_url)
  end

  def initialize(access_token:, organization_id:, api_url: "https://vault.bitwarden.eu/api", identity_url: "https://vault.bitwarden.eu/identity")
    @access_token = access_token
    @organization_id = organization_id
    @api_url = api_url
    @identity_url = identity_url
    login
  end

  def login
    bitwarden_settings = BitwardenSDKSecrets::BitwardenSettings.new(@api_url, @identity_url)
    @client = BitwardenSDKSecrets::BitwardenClient.new(bitwarden_settings)
    @client.auth.login_access_token(@access_token, nil)
  end

  def list_secrets
    @client.secrets.list(@organization_id)
  end

  def sync_secrets
    data = @client.secrets.sync(@organization_id, nil)
    secrets = data["secrets"]
    if secrets && secrets.first && secrets.first.key?("value")
      return secrets
    end
    nil
  rescue => e
    $stderr.puts "sync unavailable: #{e.message}"
    nil
  end

  def get_secret(id)
    @client.secrets.get(id)
  end

  def get_secrets_batch(ids)
    return [] if ids.empty?

    worker_count = [ids.length, 3].min
    queue = Queue.new
    ids.each { |id| queue << id }
    queue.close

    secrets = []
    mutex = Mutex.new

    workers = worker_count.times.map do
      Thread.new do
        bitwarden_settings = BitwardenSDKSecrets::BitwardenSettings.new(@api_url, @identity_url)
        client = BitwardenSDKSecrets::BitwardenClient.new(bitwarden_settings)
        client.auth.login_access_token(@access_token, nil)

        while (id = queue.pop rescue nil)
          begin
            secret = client.secrets.get(id)
            mutex.synchronize { secrets << secret }
          rescue => ex
            $stderr.puts "Failed to fetch secret #{id}: #{ex.message}"
          end
        end
      end
    end

    workers.each(&:join)
    secrets
  end

  def update_secret(id, key, value, note, project_ids)
    @client.secrets.update(@organization_id, id, key, value, note, project_ids)
  end

  def create_secret(key, value, note, project_ids)
    @client.secrets.create(@organization_id, key, value, note, project_ids)
  end

  def delete_secret(id)
    @client.secrets.delete([id])
  end

  def list_projects
    @client.projects.list(@organization_id)
  end
end
