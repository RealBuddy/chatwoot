# Brevo transactional webhook → delivery/read status of Chatwoot email messages.
# Kept out of config/routes.rb so upstream upgrades never conflict with it.
Rails.application.routes.prepend do
  post 'webhooks/brevo/:token', to: 'webhooks/brevo#process_payload', as: :brevo_email_status_webhook
end
