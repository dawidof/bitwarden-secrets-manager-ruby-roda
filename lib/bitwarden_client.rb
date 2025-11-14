# lib/bitwarden_client.rb
require "json"
require "bitwarden-sdk-secrets"

class BitwardenClient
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

  def get_secret(id)
    @client.secrets.get(id)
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
