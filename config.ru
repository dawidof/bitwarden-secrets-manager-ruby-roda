require 'rack/session'
require 'json'
require_relative "./app"

use Rack::Session::Cookie, 
  key: 'bw.session',
  secret: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  same_site: :lax,
  max_age: 86400,
  coder: Rack::Session::Cookie::Base64::JSON

run App.app