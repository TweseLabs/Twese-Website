require "rails_helper"
require_relative "burundi_sync_helpers"

RSpec.describe "Burundi CHW assignments, screenings, role and prescription guard", type: :request do
  include BurundiSyncHelpers

  let(:facility_group) { create(:facility_group) }
  let(:clinic) { create(:facility, facility_group: facility_group) }
  let(:chw) { create(:user, registration_facility: clinic, burundi_programme_role: "chw") }
  let(:other_chw) { create(:user, registration_facility: clinic, burundi_programme_role: "chw") }
  let(:clinician) { create(:user, registration_facility: clinic, burundi_programme_role: "clinician") }
  let(:patient) { create(:patient) }

  describe "patient assignments" do
    it "activates a CHW's proposed assignment when they have an active area assignment" do
      create(:chw_assignment, chw_user: chw, supervising_facility: clinic)
      id = SecureRandom.uuid

      push("patient_chw_assignments", chw, [assignment_payload(id: id, patient: patient, chw: chw)])

      expect(json["errors"]).to eq([])
      expect(PatientChwAssignment.find(id).status).to eq("active")
    end

    it "keeps it pending for a coordinator when the CHW has no active area" do
      id = SecureRandom.uuid
      push("patient_chw_assignments", chw, [assignment_payload(id: id, patient: patient, chw: chw)])

      expect(PatientChwAssignment.find(id).status).to eq("pending_server_confirmation")
    end

    it "refuses a patient already held by another CHW" do
      create(:patient_chw_assignment, patient: patient, chw_user: other_chw)
      push("patient_chw_assignments", chw, [assignment_payload(id: SecureRandom.uuid, patient: patient, chw: chw)])

      expect(json["errors"].first["schema"]).to include("patient is assigned to another CHW")
    end

    it "does not let a CHW activate an assignment by pushing status active" do
      id = SecureRandom.uuid
      push("patient_chw_assignments", chw, [assignment_payload(id: id, patient: patient, chw: chw)])
      push("patient_chw_assignments", chw, [assignment_payload(id: id, patient: patient, chw: chw, status: "active")])

      expect(PatientChwAssignment.find(id).status).to eq("pending_server_confirmation")
    end
  end

  describe "screening episodes" do
    before { create(:patient_chw_assignment, patient: patient, chw_user: chw) }

    it "accepts a screening for an assigned patient and returns it on pull" do
      id = SecureRandom.uuid
      push("screening_episodes", chw, [screening_payload(id: id, patient: patient, chw: chw, facility: clinic)])
      expect(json["errors"]).to eq([])

      pull("screening_episodes", chw)
      record = json["records"].first
      expect(record["id"]).to eq(id)
      expect(record["danger_signs"]).to eq(["chest_pain"])
      expect(record["workflow_outcome"]).to eq("urgent_clinical_assessment")
    end

    it "rejects implausible readings" do
      push("screening_episodes", chw, [screening_payload(id: SecureRandom.uuid, patient: patient, chw: chw, facility: clinic, first: [400, 80])])

      expect(json["errors"].first["schema"].join).to match(/First systolic/)
    end

    it "rejects screenings of unassigned patients" do
      push("screening_episodes", other_chw, [screening_payload(id: SecureRandom.uuid, patient: patient, chw: other_chw, facility: clinic)])

      expect(json["errors"].first["schema"]).to include("patient is not assigned to this CHW")
    end

    it "lets the supervising clinic read screenings but not submit them" do
      id = SecureRandom.uuid
      push("screening_episodes", chw, [screening_payload(id: id, patient: patient, chw: chw, facility: clinic)])

      pull("screening_episodes", clinician)
      expect(json["records"].map { |r| r["id"] }).to eq([id])

      push("screening_episodes", clinician, [screening_payload(id: SecureRandom.uuid, patient: patient, chw: clinician, facility: clinic)])
      expect(json["errors"].first["schema"].first).to match(/only CHW accounts/)
    end
  end

  describe "GET /me" do
    it "returns the programme role" do
      get "/api/v4/burundi/me", headers: burundi_headers(chw)
      expect(json["burundi_programme_role"]).to eq("chw")
    end

    it "requires authentication" do
      get "/api/v4/burundi/me", headers: burundi_headers(chw).merge("HTTP_AUTHORIZATION" => "Bearer wrong")
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "CHW prescription guard (upstream v3 endpoint)" do
    it "rejects prescription writes from CHW accounts" do
      drug = {
        id: SecureRandom.uuid, name: "Synthetic drug", dosage: "5 mg", rxnorm_code: "000", is_protocol_drug: false,
        is_deleted: false, patient_id: patient.id, facility_id: clinic.id, created_at: iso, updated_at: iso
      }
      post "/api/v3/prescription_drugs/sync", params: {prescription_drugs: [drug]}.to_json, headers: burundi_headers(chw)

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["errors"].first["id"]).to eq(drug[:id])
      expect(PrescriptionDrug.exists?(drug[:id])).to be false
    end
  end
end
