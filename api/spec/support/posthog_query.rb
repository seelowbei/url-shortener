module PosthogQuery
  ENDPOINT_URL = %r{\Ahttps://posthog\.test/api/environments/123/endpoints/(link_stats_\w+)/run\z}

  def posthog_adapter
    Analytics::PosthogAdapter.new(
      api_key: "phc_test", host: "https://posthog.test",
      secret_api_key: "phs_test", project_id: "123", query_host: "https://posthog.test", environment: "test"
    )
  end

  def stub_posthog_query(rows = {})
    stub_request(:post, ENDPOINT_URL).to_return do |request|
      name = request.uri.path[%r{endpoints/link_stats_(\w+)/run}, 1].to_sym
      { status: 200, headers: { "Content-Type" => "application/json" }, body: { results: rows.fetch(name, []) }.to_json }
    end
  end

  def endpoint_url(name)
    "https://posthog.test/api/environments/123/endpoints/link_stats_#{name}/run"
  end
end
