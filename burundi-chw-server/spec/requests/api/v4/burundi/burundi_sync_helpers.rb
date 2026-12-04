module BurundiSyncHelpers
  def burundi_headers(user, facility = user.facility)
    {
      "HTTP_X_USER_ID" => user.id,
      "HTTP_X_FACILITY_ID" => facility.id,
      "HTTP_AUTHORIZATION" => "Bearer #{user.access_token}",
      "HTTP_X_BURUNDI_CHW_API_VERSION" => "1",
      "CONTENT_TYPE" => "application/json"
    }
  end

  def push(path, user, records, facility: user.facility)
    post "/api/v4/burundi/#{path}/sync", params: {api_version: 1, records: records}.to_json, headers: burundi_headers(user, facility)
  end

  def pull(path, user, facility: user.facility, token: nil, limit: 100)
    get "/api/v4/burundi/#{path}/sync", params: {limit: limit, process_token: token}.compact, headers: burundi_headers(user, facility)
  end

  def json
    JSON.parse(response.body)
  end

  def iso(time = Time.current)
    time.utc.iso8601(3)
  end

  # Mirrors the Android ReferralPayload JSON.
  def referral_payload(id:, patient:, source:, destination:, status: "submitted_pending_sync", updated_at: Time.current, outcome_code: nil)
    {
      id: id, patient_id: patient.id, screening_episode_id: nil, source_user_id: source.id,
      originating_area_id: nil, destination_facility_id: destination.id, priority: "urgent",
      reason_codes: %w[urgent_clinical_assessment danger_sign_reported], status: status,
      requested_at: iso, due_date: Date.current.iso8601, acknowledged_at: nil, completed_at: nil,
      clinician_user_id: nil, outcome_code: outcome_code, next_action_code: nil,
      created_at: iso, updated_at: iso(updated_at), deleted_at: nil
    }
  end

  # Mirrors the Android ScreeningEpisodePayload JSON.
  def screening_payload(id:, patient:, chw:, facility:, first: [186, 114], second: [182, 110])
    {
      id: id, patient_id: patient.id, chw_user_id: chw.id, community_area_id: nil,
      supervising_facility_id: facility.id, occurred_at: iso, location_type: "household",
      consent_version: "consent-draft-0.1-unapproved", first_systolic: first[0], first_diastolic: first[1],
      second_systolic: second&.at(0), second_diastolic: second&.at(1), minutes_between_readings: 3,
      danger_signs: ["chest_pain"], special_population: "none", workflow_outcome: "urgent_clinical_assessment",
      reason_codes: ["danger_sign_reported"], decision_rule_version: "draft-0.1-unapproved",
      decision_rule_approved: false, referral_id: nil, follow_up_task_id: nil,
      created_at: iso, updated_at: iso, deleted_at: nil
    }
  end

  def assignment_payload(id:, patient:, chw:, status: "pending_server_confirmation")
    {
      id: id, patient_id: patient.id, chw_user_id: chw.id, community_area_id: nil, assigned_at: iso,
      status: status, end_reason: nil, previous_assignment_id: nil,
      created_at: iso, updated_at: iso, deleted_at: nil
    }
  end
end
