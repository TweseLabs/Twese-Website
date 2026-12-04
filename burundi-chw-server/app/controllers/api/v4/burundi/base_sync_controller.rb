# Base for the Burundi CHW sync API (v1). Push is an idempotent upsert by
# client UUID; pull pages by (updated_at, id) keyset. Every resource controller
# enforces its own role and patient-assignment scope here, on the server.
class Api::V4::Burundi::BaseSyncController < APIController
  API_VERSION = "1"
  MAX_LIMIT = 1000

  before_action :check_api_version

  def sync_from_user
    payloads = records_params.map { |p| Api::V4::Transformer.from_request(p.to_h) }

    # A record for a patient the server has not received yet (e.g. registered
    # offline and the patient push failed) is not an error in the record: the
    # client must retry later, so nothing is marked invalid.
    missing = missing_patient_ids(payloads)
    return render(json: {error: "patients not yet synced", patient_ids: missing}, status: :conflict) if missing.any?

    errors = []
    ActiveRecord::Base.transaction do
      payloads.each do |attributes|
        error = merge_one(attributes)
        errors << {id: attributes["id"], schema: Array(error)} if error.present?
      end
    end
    render json: {errors: errors}, status: :ok
  end

  def sync_to_user
    since_time, since_id = decode_process_token
    records = pull_scope
      .where("(#{model.table_name}.updated_at, #{model.table_name}.id) > (?, ?)", since_time, since_id)
      .order(:updated_at, :id)
      .limit(pull_limit)
      .to_a
    AuditLog.create_logs_async(current_user, records, "fetch", Time.current) if records.any?

    last = records.last
    token = last ? encode_process_token(last.updated_at, last.id) : encode_process_token(since_time, since_id)
    render json: {records: records.map { |r| to_response(r) }, process_token: token}, status: :ok
  end

  private

  def model
    raise NotImplementedError
  end

  # Returns nil when the record was accepted, otherwise one or more error messages.
  def merge_one(_attributes)
    raise NotImplementedError
  end

  def pull_scope
    model.none
  end

  def permitted_fields
    raise NotImplementedError
  end

  def records_params
    params.require(:records).map { |record| record.permit(*permitted_fields) }
  end

  def to_response(record)
    Api::V4::Transformer.to_response(record).except("received_at")
  end

  def check_api_version
    version = request.headers["HTTP_X_BURUNDI_CHW_API_VERSION"]
    head :upgrade_required if version.present? && version != API_VERSION
  end

  def pull_limit
    [[params[:limit].to_i, 1].max, MAX_LIMIT].min
  end

  def decode_process_token
    token = params[:process_token].presence
    return [Time.zone.at(0), "00000000-0000-0000-0000-000000000000"] unless token
    decoded = JSON.parse(Base64.decode64(token))
    [Time.zone.parse(decoded.fetch("updated_at")), decoded.fetch("id")]
  rescue JSON::ParserError, KeyError, ArgumentError, TypeError
    [Time.zone.at(0), "00000000-0000-0000-0000-000000000000"]
  end

  def encode_process_token(time, id)
    Base64.strict_encode64({updated_at: time.utc.iso8601(6), id: id}.to_json)
  end

  def missing_patient_ids(payloads)
    ids = payloads.map { |p| p["patient_id"] }.compact.uniq
    return [] if ids.empty?
    ids - Patient.with_discarded.where(id: ids).pluck(:id)
  end

  def role
    current_user.burundi_programme_role
  end

  # Patients this CHW may act on: current (active or pending) assignments to them.
  def chw_patient_ids
    PatientChwAssignment.current.where(chw_user_id: current_user.id).select(:patient_id)
  end

  def chw_owns_patient?(patient_id)
    PatientChwAssignment.current.where(chw_user_id: current_user.id, patient_id: patient_id).exists?
  end

  def merge_record(attributes)
    record = model.merge(attributes)
    return record.errors.full_messages.presence || ["invalid"] if record.merge_status == :invalid
    nil
  end
end
