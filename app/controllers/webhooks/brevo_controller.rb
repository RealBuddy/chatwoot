class Webhooks::BrevoController < ActionController::API
  def process_payload
    return head :not_found unless valid_token?

    events = parse_events
    return head :bad_request if events.nil?

    Webhooks::BrevoEventsJob.perform_later(events) if events.any?
    head :ok
  end

  private

  def valid_token?
    expected = ENV.fetch('BREVO_WEBHOOK_TOKEN', '')
    expected.present? && ActiveSupport::SecurityUtils.secure_compare(params[:token].to_s, expected)
  end

  def parse_events
    payload = JSON.parse(request.raw_post)
    Array.wrap(payload).select { |event| event.is_a?(Hash) }
  rescue JSON::ParserError
    nil
  end
end
