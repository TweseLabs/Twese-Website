require "rails_helper"
require_relative "burundi_sync_helpers"

RSpec.describe "Burundi CHW referral sync", type: :request do
  include BurundiSyncHelpers

  let(:facility_group) { create(:facility_group) }
  let(:clinic) { create(:facility, facility_group: facility_group) }
  let(:other_clinic) { create(:facility, facility_group: facility_group) }
  let(:chw) { create(:user, registration_facility: clinic, burundi_programme_role: "chw") }
  let(:other_chw) { create(:user, registration_facility: clinic, burundi_programme_role: "chw") }
  let(:clinician) { create(:user, registration_facility: clinic, burundi_programme_role: "clinician") }
  let(:other_clinician) { create(:user, registration_facility: other_clinic, burundi_programme_role: "clinician") }
  let(:legacy_user) { create(:user, registration_facility: clinic) }
  let(:patient) { create(:patient) }
  let(:referral_id) { SecureRandom.uuid }

  before { create(:patient_chw_assignment, patient: patient, chw_user: chw) }

  def push_new_referral(user = chw)
    push("referrals", user, [referral_payload(id: referral_id, patient: patient, source: user, destination: clinic)])
  end

  describe "CHW push" do
    it "stores the referral as received by the clinic and records the status history" do
      push_new_referral

      expect(response).to have_http_status(:ok)
      expect(json["errors"]).to eq([])
      referral = ChwReferral.find(referral_id)
      expect(referral.status).to eq("received")
      expect(referral.received_at).to be_present
      expect(referral.status_events.order(:created_at).pluck(:from_status, :to_status, :actor_role))
        .to eq([[nil, "submitted_pending_sync", "chw"], ["submitted_pending_sync", "received", "server"]])
    end

    it "is idempotent: retrying the same batch creates no duplicate and no extra history" do
      push_new_referral
      push_new_referral

      expect(json["errors"]).to eq([])
      expect(ChwReferral.where(id: referral_id).count).to eq(1)
      expect(ChwReferralStatusEvent.where(chw_referral_id: referral_id).count).to eq(2)
    end

    it "rejects a referral for a patient not assigned to the CHW" do
      push_new_referral(other_chw)

      expect(json["errors"].map { |e| e["id"] }).to eq([referral_id])
      expect(json["errors"].first["schema"]).to include("patient is not assigned to this CHW")
      expect(ChwReferral.exists?(referral_id)).to be false
    end

    it "rejects a referral whose source is another user" do
      push("referrals", chw, [referral_payload(id: referral_id, patient: patient, source: other_chw, destination: clinic)])

      expect(json["errors"].first["schema"]).to include("source_user_id must be the submitting user")
    end

    it "does not let a CHW accept or complete a referral" do
      push_new_referral
      push("referrals", chw, [referral_payload(id: referral_id, patient: patient, source: chw, destination: clinic, status: "accepted")])

      expect(json["errors"].first["schema"].first).to match(/chw may not move a referral from received to accepted/)
      expect(ChwReferral.find(referral_id).status).to eq("received")
    end

    it "returns 409 and stores nothing when the patient has not reached the server yet" do
      ghost = build(:patient)
      push("referrals", chw, [referral_payload(id: referral_id, patient: ghost, source: chw, destination: clinic)])

      expect(response).to have_http_status(:conflict)
      expect(ChwReferral.exists?(referral_id)).to be false
    end

    it "rejects users without a programme role" do
      push("referrals", legacy_user, [referral_payload(id: referral_id, patient: patient, source: legacy_user, destination: clinic)])

      expect(json["errors"].first["schema"]).to include("your role may not submit referrals")
    end

    it "refuses an unsupported API version" do
      post "/api/v4/burundi/referrals/sync",
        params: {records: []}.to_json,
        headers: burundi_headers(chw).merge("HTTP_X_BURUNDI_CHW_API_VERSION" => "2")

      expect(response).to have_http_status(:upgrade_required)
    end
  end

  describe "clinician disposition" do
    before { push_new_referral }

    it "lets the destination clinic accept, then complete with an outcome" do
      push("referrals", clinician, [referral_payload(id: referral_id, patient: patient, source: chw, destination: clinic, status: "accepted")])
      expect(json["errors"]).to eq([])
      accepted = ChwReferral.find(referral_id)
      expect(accepted.status).to eq("accepted")
      expect(accepted.acknowledged_at).to be_present
      expect(accepted.clinician_user_id).to eq(clinician.id)

      push("referrals", clinician, [referral_payload(id: referral_id, patient: patient, source: chw, destination: clinic, status: "completed", outcome_code: "htn_confirmed_treatment_started")])
      expect(json["errors"]).to eq([])
      completed = ChwReferral.find(referral_id)
      expect(completed.status).to eq("completed")
      expect(completed.completed_at).to be_present
      expect(completed.outcome_code).to eq("htn_confirmed_treatment_started")
      expect(completed.status_events.pluck(:to_status)).to eq(%w[submitted_pending_sync received accepted completed])
    end

    it "requires an outcome to complete" do
      push("referrals", clinician, [referral_payload(id: referral_id, patient: patient, source: chw, destination: clinic, status: "accepted")])
      push("referrals", clinician, [referral_payload(id: referral_id, patient: patient, source: chw, destination: clinic, status: "completed")])

      expect(json["errors"].first["schema"]).to include("completing a referral requires outcome_code")
      expect(ChwReferral.find(referral_id).status).to eq("accepted")
    end

    it "does not let a clinician at another facility act on it" do
      push("referrals", other_clinician, [referral_payload(id: referral_id, patient: patient, source: chw, destination: clinic, status: "accepted")], facility: other_clinic)

      expect(json["errors"].first["schema"]).to include("referral is for another facility")
    end

    it "does not let a clinician skip straight to completed" do
      push("referrals", clinician, [referral_payload(id: referral_id, patient: patient, source: chw, destination: clinic, status: "completed", outcome_code: "x")])

      expect(json["errors"].first["schema"].first).to match(/no transition from received to completed/)
    end
  end

  describe "pull" do
    before { push_new_referral }

    it "gives the CHW their referral with the server status, in the app's JSON shape" do
      pull("referrals", chw)

      expect(response).to have_http_status(:ok)
      record = json["records"].single_element
      expect(record["id"]).to eq(referral_id)
      expect(record["status"]).to eq("received")
      expect(record.keys).to include("created_at", "updated_at", "deleted_at", "due_date", "reason_codes")
      expect(record.keys).not_to include("device_created_at", "device_updated_at", "received_at")
      expect(json["process_token"]).to be_present
    end

    it "shows the clinician only referrals for their facility" do
      pull("referrals", clinician)
      expect(json["records"].map { |r| r["id"] }).to eq([referral_id])

      pull("referrals", other_clinician, facility: other_clinic)
      expect(json["records"]).to eq([])
    end

    it "does not show another CHW's referrals" do
      pull("referrals", other_chw)
      expect(json["records"]).to eq([])
    end

    it "returns only changes after the process token" do
      pull("referrals", chw)
      token = json["process_token"]

      pull("referrals", chw, token: token)
      expect(json["records"]).to eq([])

      travel 1.second do
        push("referrals", clinician, [referral_payload(id: referral_id, patient: patient, source: chw, destination: clinic, status: "accepted")])
      end
      pull("referrals", chw, token: token)
      expect(json["records"].map { |r| r["status"] }).to eq(["accepted"])
    end

    it "pages with a limit without repeating records" do
      2.times do |i|
        p = create(:patient)
        create(:patient_chw_assignment, patient: p, chw_user: chw)
        push("referrals", chw, [referral_payload(id: SecureRandom.uuid, patient: p, source: chw, destination: clinic)])
      end

      seen = []
      token = nil
      3.times do
        pull("referrals", chw, token: token, limit: 1)
        seen += json["records"].map { |r| r["id"] }
        token = json["process_token"]
      end
      pull("referrals", chw, token: token, limit: 1)

      expect(seen.uniq.size).to eq(3)
      expect(json["records"]).to eq([])
    end
  end
end

class Array
  def single_element
    raise "expected exactly one element, got #{size}" unless size == 1
    first
  end
end
