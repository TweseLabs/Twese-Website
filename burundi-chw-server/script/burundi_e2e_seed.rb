# Seeds SYNTHETIC data for the Android <-> server end-to-end referral sync test.
# Run against a throwaway database only:
#   TEST_ENV_NUMBER=_e2e RAILS_ENV=test bin/rails runner script/burundi_e2e_seed.rb > e2e.json
require "factory_bot_rails"
require "faker"
include FactoryBot::Syntax::Methods

abort("refusing to seed outside the test environment") unless Rails.env.test?

# Same helper the spec suite defines in spec/rails_helper.rb, used by the factories.
module FactoryBot
  class SyntaxRunner
    def common_org
      @common_org ||= Organization.find_or_create_by!(name: "Common Test Organization")
    end
  end
end

# Region tree root, as spec/rails_helper.rb sets up before the suite.
Region.root || Region.create!(name: "Burundi (synthetic)", region_type: Region.region_types[:root], path: "burundi_synthetic")

facility_group = create(:facility_group, name: "Synthetic Burundi pilot group")
clinic = create(:facility, facility_group: facility_group, name: "Synthetic Health Centre")
chw = create(:user, registration_facility: clinic, full_name: "Synthetic CHW", burundi_programme_role: "chw")
clinician = create(:user, registration_facility: clinic, full_name: "Synthetic Clinician", burundi_programme_role: "clinician")
area = create(:community_area, name: "Synthetic colline")
create(:chw_assignment, chw_user: chw, community_area: area, supervising_facility: clinic)
patient = create(:patient, full_name: "Synthetic Person A", registration_facility: clinic)

puts({
  facility_id: clinic.id,
  patient_id: patient.id,
  chw: {id: chw.id, access_token: chw.access_token},
  clinician: {id: clinician.id, access_token: clinician.access_token}
}.to_json)
