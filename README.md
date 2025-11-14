# Bitwarden Secrets Mass Editor

A simple web application built with Roda for mass editing Bitwarden Secrets Manager secrets.

## Features

- Login with Bitwarden access token and organization ID
- List all secrets in the organization
- Mass edit secrets (key, value, note, project IDs)
- Create new secrets
- Simple web UI

## Setup

1. Install dependencies:
   ```bash
   bundle install
   ```

2. Get your Bitwarden access token and organization ID from Bitwarden Secrets Manager.

3. Run the app:
   ```bash
   bundle exec rackup
   ```

4. Open http://localhost:9292 in your browser.

## Usage

1. Enter your access token and organization ID on the login page.
2. View and edit secrets in the table.
3. Modify fields and click "Update Secrets" to save changes.
4. Use the create form to add new secrets.

## Security Note

This is a basic implementation. In production, use HTTPS, proper session management, and secure secrets storage. The session secret should be changed to a random 64+ character string.