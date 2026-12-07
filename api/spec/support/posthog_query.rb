module PosthogQuery
  QUERY_URL = "https://posthog.test/api/projects/123/query/".freeze

  def posthog_adapter
    Analytics::PosthogAdapter.new(
      api_key: "phc_test", host: "https://posthog.test",
      personal_api_key: "phx_test", project_id: "123", query_host: "https://posthog.test", environment: "test"
    )
  end

  def stub_posthog_query(rows = {})
    stub_request(:post, QUERY_URL).to_return do |request|
      name = JSON.parse(request.body).fetch("name").delete_prefix("link_stats_").to_sym
      { status: 200, headers: { "Content-Type" => "application/json" }, body: { results: rows.fetch(name, []) }.to_json }
    end
  end
end
