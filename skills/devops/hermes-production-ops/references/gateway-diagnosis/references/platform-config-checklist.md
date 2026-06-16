# Minimal Feishu Platform Config (v0.10.0+)

# Add this to ~/.hermes/config.yaml under 'platforms:'
platforms:
  feishu:
    app_id: "cli_xxxxxxxxxxxxxxxx"  # ← from Feishu Developer Console
    app_secret: "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"  # ← from Feishu Developer Console
    verification_token: "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"  # ← from Feishu Bot Settings
    # Optional but recommended:
    # enabled: true
    # webhook_url: "https://your-domain.com/hermes/feishu"  # if using reverse proxy

# Then run:
# hermes gateway setup  # to validate & register
# hermes gateway restart