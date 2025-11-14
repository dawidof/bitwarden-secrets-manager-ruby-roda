require 'bitwarden-sdk-secrets'

token = "0.99bd299c-e90a-4970-a591-b395009ea64f.K8QaT6zer1Ij9eow1EaEMdrS6YrLl7:Ep2384ZtAb+Ds3i+2s3y9w=="
organization_id = "6a2f4990-b785-44a3-a649-b393008da7bd"
state_file = nil

# Configuring the URLS is optional, set them to nil to use the default values
api_url = "https://vault.bitwarden.eu/api"
identity_url = "https://vault.bitwarden.eu/identity"

bitwarden_settings = BitwardenSDKSecrets::BitwardenSettings.new(api_url, identity_url)

bw_client = BitwardenSDKSecrets::BitwardenClient.new(bitwarden_settings)

# Check auth methods
puts "Auth methods:"
puts bw_client.auth.methods.grep(/login/).inspect

# Try to login
begin
  response = bw_client.auth.login_access_token(token, state_file)
  puts "Login response: #{response.inspect}"
rescue => e
  puts "Login error: #{e.message}"
end

# Try to list secrets
begin
  secrets = bw_client.secrets.list(organization_id)
  puts "Secrets count: #{secrets.length rescue 'N/A'}"
  puts "Secrets: #{secrets.inspect}"
  
  # Get detailed info for the first secret
  if secrets && secrets.length > 0
    secret_id = secrets[0]['id']
    puts "\nGetting detailed secret info for ID: #{secret_id}"
    detailed = bw_client.secrets.get(secret_id)
    puts "Detailed secret: #{detailed.inspect}"
    puts "Value field: '#{detailed['value'].inspect}'"
  end
rescue => e
  puts "Error listing secrets: #{e.message}"
end
