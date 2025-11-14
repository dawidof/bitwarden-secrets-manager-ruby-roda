# 🔐 Bitwarden Secrets Mass Editor

A modern, professional web application for managing and mass-editing Bitwarden Secrets Manager secrets with a beautiful, intuitive interface.

## ✨ Features

### Core Functionality

- **Secure Authentication** - Login with Bitwarden access token and organization ID
- **View All Secrets** - Browse all secrets in your organization at once
- **Mass Edit** - Edit key, value, note, and project assignments for multiple secrets simultaneously
- **Create Secrets** - Add new secrets directly from the web interface
- **Delete Secrets** - Remove secrets with confirmation
- **Project Filtering** - Filter and view secrets by project
- **Project Comparison** - Compare keys across multiple projects to identify differences
- **Find Duplicates** - Automatically detect and manage duplicate secret keys

### User Experience

- **Modern Design** - Clean, minimalist interface with professional styling
- **Responsive Layout** - Works seamlessly on desktop and tablet devices
- **Inline Editing** - Edit secrets directly in the table for quick updates
- **Real-time Validation** - Immediate feedback on actions
- **Project Management** - View projects, copy secrets between projects, and organize by project

### Technical Features

- **Built with Roda** - Fast, lightweight Ruby web framework
- **Session Management** - Secure session handling for authenticated users
- **Error Handling** - Clear, user-friendly error messages
- **Note Column Toggle** - Show/hide the note column for privacy or screen space

## 📸 Screenshots

### Create New Secret and dashboard

![Login](./screens/Screenshot%202025-11-14%20at%2012.34.27.png)

### Secrets Management Dashboard

![Secrets List](./screens/Screenshot%202025-11-14%20at%2012.34.36.png)

### Login Page

![Create Secret](./screens/Screenshot%202025-11-14%20at%2012.34.52.png)

### where to find organization_id

![Projects](./screens/Screenshot%202025-11-14%20at%2012.35.26.png)

### Create access token

![Compare](./screens/Screenshot%202025-11-14%20at%2012.35.53.png)

## 🚀 Getting Started

### Prerequisites

- Ruby 3.0 or higher
- Bundler
- Bitwarden Secrets Manager account with access token and organization ID

### Installation

1. **Clone the repository**
   
   ```bash
   git clone <repository-url>
   cd bw-editor
   ```

2. **Install dependencies**
   
   ```bash
   bundle install
   ```

3. **Obtain Bitwarden credentials**
   
   - Log in to your Bitwarden Secrets Manager account
   - Generate an access token for your service account
   - Note your organization ID

4. **Run the application**
   
   ```bash
   bundle exec rackup
   ```
   
   The app will start on `http://localhost:9292`
   
   Or specify a custom port:
   
   ```bash
   bundle exec rackup -p 3000
   ```

### Development

To run with automatic reloading:

```bash
bundle exec rackup --reload
```

## 📖 Usage Guide

### 1. Login

- Enter your **Access Token** and **Organization ID** on the login page
- Click **Login** to authenticate with your Bitwarden account

### 2. View Secrets

- The dashboard displays all secrets from your organization in a table format
- Each row represents one secret with columns for Key, Value, Note, and Project
- Use the **Project Filter** dropdown to view secrets from a specific project
- Statistics badge shows the total number of secrets

### 3. Edit Secrets

- Click on any cell in the table to edit the value directly
- Modify the key, value, note, or project assignment
- Click **Update Secrets** to save your changes

### 4. Create New Secret

- Use the **Create New Secret** form on the right sidebar
- Enter:
  - **Key** - The secret identifier (required)
  - **Value** - The secret value (optional, can be added later)
  - **Note** - Additional information (optional)
  - **Project** - Assign to a project (optional)
- Click **Create Secret** to add it to your organization

### 5. Delete Secrets

- Scroll to the right side of any row
- Click the red **Delete** button
- Confirm the deletion in the popup

### 6. Manage Projects

- Navigate to the **Projects** page via the sidebar
- View all projects and their secret counts
- **View Secrets** - Click to see all secrets in that project
- **Copy Project** - Copy all secrets from one project to another
- **Copy Secrets Between Projects** - Use the form at the bottom to transfer secrets

### 7. Compare Projects

- Navigate to **Compare Projects**
- View a matrix showing which secrets (keys) exist in each project
- Green **YES** - Key exists in project
- Red **NO** - Key is missing from project
- Helpful for identifying gaps and inconsistencies across projects

## 🏗️ Project Structure

```
bw-editor/
├── app.rb                 # Main Roda application
├── config.ru             # Rack configuration
├── Gemfile              # Ruby dependencies
├── lib/
│   └── bitwarden_client.rb  # Bitwarden SDK wrapper
├── views/               # ERB templates
│   ├── login.erb       # Login page
│   ├── secrets.erb     # Secrets dashboard
│   ├── edit_secret.erb # Individual secret editor
│   ├── projects.erb    # Project management
│   ├── compare.erb     # Project comparison
│   └── index.erb       # Placeholder
├── public/
│   └── styles.css      # Base stylesheet
└── screens/            # Screenshot images
```

## 🔧 Configuration

### Session Management

Sessions are stored in-memory by default. For production, consider using a persistent session store like Redis.

## 🔒 Security Considerations

### ⚠️ Important Security Notes

1. **HTTPS Required** - Always use HTTPS in production to protect credentials in transit
2. **Session Secret** - Change the default session secret to a strong, random string
3. **Access Control** - Implement proper authentication and authorization for multi-user environments
4. **Credential Storage** - Never commit access tokens or organization IDs to version control
5. **Network Security** - Restrict access to this application on your network
6. **Audit Logging** - Consider implementing audit logging for compliance requirements

### 🎨 Design

This application features a modern, minimalist design with:

- **Dark Navy/Slate Primary Colors** - Professional and easy on the eyes
- **Off-white Backgrounds** - Reduces eye strain
- **Green Accents** - Highlights success actions and create operations
- **Red Accents** - Clearly marks destructive actions
- **Subtle Shadows** - Depth without overwhelming visual weight
- **Clean Typography** - System fonts for fast loading and consistency

## 📦 Dependencies

- **roda** - Lightweight web framework
- **rack** - HTTP server interface
- **puma** - High-performance Ruby web server
- **bitwarden-sdk-secrets** - Official Bitwarden Secrets Manager SDK
- **tilt** - Template abstraction layer
- **rack-session** - Session management

See `Gemfile` for complete dependencies and versions.

## 🐛 Troubleshooting

### Connection Issues

- Verify your access token is valid and not expired
- Confirm your organization ID is correct
- Check network connectivity to Bitwarden servers

### Session Errors

- Clear browser cookies and log in again
- Restart the application server

### Missing Secrets

- Verify the project filter is not restricting the view
- Confirm your account has permissions to view all secrets



## 👤 Support

For issues or questions:

1. Check the troubleshooting section above
2. Review Bitwarden's official documentation
3. Create an issue in the repository