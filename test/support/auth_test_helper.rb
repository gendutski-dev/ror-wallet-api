module AuthTestHelper
  def auth_headers_for(user)
    _session, token = Session.issue_for(user)
    { "Authorization" => "Bearer #{token}" }
  end

  def json
    JSON.parse(response.body)
  end
end
