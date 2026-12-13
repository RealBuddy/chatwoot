require 'rails_helper'

RSpec.describe 'Webhooks::BrevoController', type: :request do
  let(:event) { { 'event' => 'delivered', 'message-id' => 'conversation/x/messages/1@example.com' } }

  def post_event(token, body)
    post "/webhooks/brevo/#{token}", params: body, headers: { 'CONTENT_TYPE' => 'application/json' }
  end

  around do |example|
    with_modified_env(BREVO_WEBHOOK_TOKEN: 'secret-token') { example.run }
  end

  it 'rejects a wrong token' do
    expect { post_event('wrong', event.to_json) }.not_to have_enqueued_job(Webhooks::BrevoEventsJob)
    expect(response).to have_http_status(:not_found)
  end

  it 'enqueues a single event' do
    expect { post_event('secret-token', event.to_json) }.to have_enqueued_job(Webhooks::BrevoEventsJob).with([event])
    expect(response).to have_http_status(:ok)
  end

  it 'enqueues a batch of events' do
    expect { post_event('secret-token', [event, event].to_json) }.to have_enqueued_job(Webhooks::BrevoEventsJob).with([event, event])
  end

  it 'rejects a body that is not JSON' do
    post_event('secret-token', 'not json')
    expect(response).to have_http_status(:bad_request)
  end

  context 'when no token is configured' do
    around do |example|
      with_modified_env(BREVO_WEBHOOK_TOKEN: '') { example.run }
    end

    it 'rejects every request' do
      post_event('', event.to_json)
      expect(response).to have_http_status(:not_found)
    end
  end
end
