require "rails_helper"

RSpec.describe Webhooks::HttpClient do
  subject(:post_json) do
    described_class.post_json(
      url: url,
      body: request_body,
      headers: headers,
      timeout_seconds: 2
    )
  end

  let(:url) { "https://example.com/webhooks" }
  let(:request_body) { { event: "order.created", order_id: 123 } }
  let(:headers) { {} }

  it "returns a successful 200 response" do
    stub_request(:post, url).to_return(status: 200, body: "OK")

    result = post_json

    expect(result).to be_success
    expect(result.status_code).to eq(200)
    expect(result.body).to eq("OK")
    expect(result.error).to be_nil
  end

  it "returns a successful 204 response" do
    stub_request(:post, url).to_return(status: 204)

    result = post_json

    expect(result).to be_success
    expect(result.status_code).to eq(204)
  end

  it "returns a failed response with status and body for HTTP 500" do
    stub_request(:post, url).to_return(status: 500, body: "Server error")

    result = post_json

    expect(result).not_to be_success
    expect(result.status_code).to eq(500)
    expect(result.body).to eq("Server error")
    expect(result.error).to be_nil
  end

  it "returns HTTP_TIMEOUT for timeouts" do
    stub_request(:post, url).to_timeout

    result = post_json

    expect(result).not_to be_success
    expect(result.status_code).to be_nil
    expect(result.error).to eq(Webhooks::Errors::HTTP_TIMEOUT)
  end

  it "returns NETWORK_ERROR for network errors" do
    stub_request(:post, url).to_raise(SocketError.new("connection failed"))

    result = post_json

    expect(result).not_to be_success
    expect(result.status_code).to be_nil
    expect(result.error).to eq(Webhooks::Errors::NETWORK_ERROR)
  end

  it "sends the body as JSON" do
    request = stub_request(:post, url).with(
      body: JSON.generate(request_body),
      headers: { "Content-Type" => "application/json" }
    ).to_return(status: 200)

    post_json

    expect(request).to have_been_requested
  end

  it "sends a pre-serialized JSON body unchanged" do
    serialized_body = '{"event":"order.created","order_id":123}'
    request = stub_request(:post, url).with(
      body: serialized_body
    ).to_return(status: 200)

    described_class.post_json(url: url, body: serialized_body)

    expect(request).to have_been_requested
  end

  it "sends custom headers" do
    headers["X-Webhook-Signature"] = "signature"
    request = stub_request(:post, url).with(
      headers: { "X-Webhook-Signature" => "signature" }
    ).to_return(status: 200)

    post_json

    expect(request).to have_been_requested
  end

  it "measures request duration in milliseconds" do
    stub_request(:post, url).to_return(status: 200)

    result = post_json

    expect(result.duration_ms).to be_an(Integer)
    expect(result.duration_ms).to be >= 0
  end
end
