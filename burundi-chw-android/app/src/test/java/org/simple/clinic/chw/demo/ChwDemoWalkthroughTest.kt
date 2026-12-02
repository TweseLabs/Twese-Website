package org.simple.clinic.chw.demo

import android.app.Application
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.simple.clinic.R
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage
import com.google.common.truth.Truth.assertThat
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.simple.clinic.TestData
import org.simple.clinic.chw.ContactMethod
import org.simple.clinic.chw.ContactOutcome
import org.simple.clinic.chw.ReportedMedicineAvailability
import org.simple.clinic.chw.ScreeningLocationType
import org.simple.clinic.chw.access.ChwRole
import org.simple.clinic.chw.area.PatientChwAssignment
import org.simple.clinic.chw.followup.ChwContact
import org.simple.clinic.chw.followup.ChwFollowUpTask
import org.simple.clinic.chw.followup.FollowUpPlanResult
import org.simple.clinic.chw.followup.FollowUpPlanner
import org.simple.clinic.chw.followup.FollowUpRequest
import org.simple.clinic.chw.followup.entry.FollowUpContent
import org.simple.clinic.chw.followup.entry.FollowUpForm
import org.simple.clinic.chw.home.ChwHomeContent
import org.simple.clinic.chw.home.ChwHomeState
import org.simple.clinic.chw.patient.ChwPatientContent
import org.simple.clinic.chw.patient.ChwPatientHistory
import org.simple.clinic.chw.patient.ChwPatientState
import org.simple.clinic.chw.queue.ChwWorkQueue
import org.simple.clinic.chw.referral.Referral
import org.simple.clinic.chw.screening.BpReading
import org.simple.clinic.chw.screening.DangerSign
import org.simple.clinic.chw.screening.PlanResult
import org.simple.clinic.chw.screening.ScreeningClassifier
import org.simple.clinic.chw.screening.ScreeningEpisode
import org.simple.clinic.chw.screening.ScreeningInput
import org.simple.clinic.chw.screening.ScreeningPlanner
import org.simple.clinic.chw.screening.ScreeningProtocol
import org.simple.clinic.chw.screening.ScreeningRequest
import org.simple.clinic.chw.screening.SpecialPopulation
import org.simple.clinic.chw.screening.entry.NewScreeningContent
import org.simple.clinic.chw.screening.entry.NewScreeningModel
import org.simple.clinic.chw.screening.entry.SavedScreening
import org.simple.clinic.common.ui.theme.SimpleTheme
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.util.UUID

/**
 * Scripted walkthrough of the CHW pilot flow using SYNTHETIC data only.
 *
 * Every decision (triage outcome, referral, task, work-queue bucket, follow-up result) is produced
 * by the real production classes; the screenshots render the real production composables with
 * that state. What it does NOT exercise: Room persistence, Dagger wiring, navigation, login and
 * the (non-existent) server.
 *
 * Run with: ./gradlew :app:testQaDebugUnitTest --tests "*ChwDemoWalkthroughTest" -PrecordChwScreenshots
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], application = Application::class, qualifiers = "w411dp-h1800dp-xhdpi")
class ChwDemoWalkthroughTest {

  @get:Rule
  val compose = createAndroidComposeRule<ComponentActivity>()

  private val outDir = File("build/outputs/roborazzi/chw-demo").apply { mkdirs() }
  private val transcript = StringBuilder()

  private val today = LocalDate.parse("2026-12-02")
  private val chw = UUID.fromString("00000000-0000-4000-8000-0000000000c1")
  private val clinic = UUID.fromString("00000000-0000-4000-8000-0000000000f1")
  private val amina = UUID.fromString("00000000-0000-4000-8000-0000000000a1")
  private val jean = UUID.fromString("00000000-0000-4000-8000-0000000000a2")
  private val names = mapOf(amina to "Synthetic Person A", jean to "Synthetic Person B")
  private val protocol = ScreeningProtocol.DRAFT_UNAPPROVED
  private var seq = 0L
  private val ids: () -> UUID = { UUID(0x5EED, ++seq) }

  private fun log(line: String) {
    transcript.appendLine(line)
    println(line)
  }

  private var screen by mutableStateOf<(@Composable () -> Unit)?>(null)
  private var hostStarted = false

  private fun shot(name: String, content: @Composable () -> Unit) {
    if (!hostStarted) {
      compose.activity.setTheme(R.style.Theme_Simple)
      compose.setContent { SimpleTheme { screen?.invoke() } }
      hostStarted = true
    }
    screen = content
    compose.waitForIdle()
    compose.onRoot().captureRoboImage(File(outDir, "$name.png").path)
    log("   [screenshot] $name.png")
  }

  private fun at(hour: Int, minute: Int = 0) = Instant.parse("2026-12-02T%02d:%02d:00Z".format(hour, minute))

  @Test
  fun chw_pilot_walkthrough() {
    val tasks = mutableListOf<ChwFollowUpTask>()
    val referrals = mutableListOf<Referral>()
    val assignments = mutableListOf<PatientChwAssignment>()
    val episodes = mutableListOf<ScreeningEpisode>()
    val contacts = mutableListOf<ChwContact>()

    fun upsertTasks(updated: List<ChwFollowUpTask>) {
      updated.forEach { u -> tasks.removeAll { it.id == u.id }; tasks += u }
    }

    fun homeState() = ChwHomeState(
        role = ChwRole.CHW, isDemoRole = true, demoAllowed = true, protocolApproved = protocol.approved,
        areaName = "DEMO synthetic colline, DEMO commune", clinicName = "Synthetic Health Centre",
        hasAssignment = true,
        pendingUploads = episodes.size + referrals.size + tasks.size + contacts.size + assignments.size,
        serverSyncEnabled = false,
        assignedPatients = assignments.map { it.patientId }.distinct().size,
        sections = ChwWorkQueue.build(today, tasks.filter { it.status.code == "open" }, referrals),
        names = names
    )

    log("=== Burundi CHW pilot walkthrough (synthetic data, protocol ${protocol.version}, approved=${protocol.approved}) ===")
    log("1. CHW opens the Community tab: nothing assigned yet.")
    shot("01_home_empty") { ChwHomeContent(homeState(), {}, {}, {}) }

    // ---- Screening 1: urgent ----
    log("2. CHW screens Synthetic Person A at home: 186/114 then 182/110, reports chest pain.")
    val formA = NewScreeningModel.create(amina).copy(
        patientName = names[amina], clinicName = "Synthetic Health Centre", protocolApproved = false, isChwRole = true,
        consentGiven = true, firstSystolic = "186", firstDiastolic = "114", firstSavedAt = at(9),
        secondSystolic = "182", secondDiastolic = "110", secondSavedAt = at(9, 3),
        dangerSigns = setOf(DangerSign.CHEST_PAIN), population = SpecialPopulation.NONE
    )
    shot("02_screening_form_filled") { NewScreeningContent(formA, { at(9, 3) }, {}, {}) }

    val planner = ScreeningPlanner(ScreeningClassifier(protocol), ids)
    val resultA = planner.plan(request(amina, at(9, 4), formA.firstReading!!, formA.secondReading, 3, formA.dangerSigns), assignments.filter { it.patientId == amina }, emptyList())
    resultA as PlanResult.Planned
    log("   -> triage: ${resultA.classification.outcome.code} because ${resultA.classification.reasons.map { it.code }}")
    log("   -> referral: priority=${resultA.plan.referral!!.priority.code} status=${resultA.plan.referral!!.status.code} due=${resultA.plan.referral!!.dueDate}")
    log("   -> task: ${resultA.plan.newTask.type.code} due ${resultA.plan.newTask.dueDate}; assignment ${resultA.plan.newPatientAssignment!!.status.code}")
    assertThat(resultA.classification.outcome.code).isEqualTo("urgent_clinical_assessment")
    episodes += resultA.plan.episode; referrals += resultA.plan.referral!!; tasks += resultA.plan.newTask; assignments += resultA.plan.newPatientAssignment!!
    shot("03_screening_result_urgent") {
      NewScreeningContent(formA.copy(saved = SavedScreening(resultA.classification.outcome, resultA.plan.newTask.dueDate, false)), { at(9, 4) }, {}, {})
    }

    // ---- Screening 2: single elevated reading -> repeat, then confirmation ----
    log("3. CHW screens Synthetic Person B: only one reading 152/96, no danger signs.")
    val resultB1 = planner.plan(request(jean, at(10), BpReading(152, 96), null, null, setOf(DangerSign.NONE)), assignments.filter { it.patientId == jean }, emptyList()) as PlanResult.Planned
    log("   -> triage: ${resultB1.classification.outcome.code} (${resultB1.classification.reasons.map { it.code }}); task ${resultB1.plan.newTask.type.code} due ${resultB1.plan.newTask.dueDate}; no referral=${resultB1.plan.referral == null}")
    episodes += resultB1.plan.episode; tasks += resultB1.plan.newTask; assignments += resultB1.plan.newPatientAssignment!!

    log("4. A colleague CHW (not assigned) tries to screen Synthetic Person B.")
    val other = planner.plan(request(jean, at(10, 30), BpReading(150, 95), null, null, setOf(DangerSign.NONE), chwId = UUID.randomUUID()), assignments.filter { it.patientId == jean }, emptyList())
    log("   -> $other")

    log("5. Assigned CHW re-screens Synthetic Person B (two readings 148/94, 146/92) — same patient, no duplicate.")
    val resultB2 = planner.plan(request(jean, at(11), BpReading(148, 94), BpReading(146, 92), 4, setOf(DangerSign.NONE)), assignments.filter { it.patientId == jean }, tasks.filter { it.patientId == jean }) as PlanResult.Planned
    log("   -> triage: ${resultB2.classification.outcome.code}; new assignment created=${resultB2.plan.newPatientAssignment != null}; completed repeat task=${resultB2.plan.tasksToComplete.map { it.type.code }}")
    episodes += resultB2.plan.episode; referrals += resultB2.plan.referral!!; upsertTasks(resultB2.plan.tasksToComplete + resultB2.plan.newTask)

    log("6. Community tab now shows the work queue (each person once, most urgent section first).")
    homeState().sections.forEach { (section, items) -> log("   ${section.name}: ${items.map { names[it.patientId] + " / " + (it.referralStatus?.code ?: it.taskType?.code) }}") }
    shot("04_home_work_queue") { ChwHomeContent(homeState(), {}, {}, {}) }

    log("7. CHW opens Synthetic Person B: community screenings vs clinic BP are labelled separately.")
    val clinicBp = TestData.bloodPressureMeasurement(patientUuid = jean, systolic = 158, diastolic = 98, recordedAt = Instant.parse("2026-10-15T08:00:00Z"), deletedAt = null)
    val patientState = ChwPatientState(
        patientName = names[jean], myUserId = chw, role = ChwRole.CHW,
        assignments = assignments.filter { it.patientId == jean },
        history = ChwPatientHistory.merge(episodes.filter { it.patientId == jean }, listOf(clinicBp), contacts.filter { it.patientId == jean }),
        referrals = referrals.filter { it.patientId == jean },
        openTasks = tasks.filter { it.patientId == jean && it.status.code == "open" }
    )
    shot("05_patient_view") { ChwPatientContent(patientState, {}, {}, {}) }

    // ---- Follow-up ----
    log("8. Follow-up visit to Synthetic Person A (same simulated day, after the urgent referral): reached, 150/92, no danger signs, ran out of medicine.")
    val form = FollowUpForm(outcome = ContactOutcome.REACHED, systolic = "150", diastolic = "92", dangerSigns = setOf(DangerSign.NONE),
        medicine = ReportedMedicineAvailability.RAN_OUT, nextInDays = 30)
    shot("06_follow_up_form") { FollowUpContent(form, false, false, null, {}, {}, {}) }
    val urgentTask = tasks.first { it.patientId == amina }
    val fu = FollowUpPlanner(ScreeningClassifier(protocol), ids).plan(
        FollowUpRequest(amina, chw, ChwRole.CHW, null, clinic, urgentTask.id, at(15), today, ContactMethod.HOME_VISIT,
            ContactOutcome.REACHED, BpReading(150, 92), setOf(DangerSign.NONE), ReportedMedicineAvailability.RAN_OUT, false, today.plusDays(30), null),
        assignments.filter { it.patientId == amina }, tasks.filter { it.patientId == amina }
    ) as FollowUpPlanResult.Planned
    log("   -> contact saved (outcome=${fu.plan.contact.outcome.code}, medicine=${fu.plan.contact.medicineAvailability.code}); task ${urgentTask.type.code} -> ${fu.plan.updatedTasks.single().status.code}; next ${fu.plan.newTask!!.type.code} due ${fu.plan.newTask!!.dueDate}; urgent referral=${fu.plan.urgentReferral != null}")
    contacts += fu.plan.contact; upsertTasks(fu.plan.updatedTasks + fu.plan.newTask!!)
    shot("07_follow_up_saved") { FollowUpContent(form, false, true, null, {}, {}, {}) }

    log("9. Referral status after all this: ${referrals.map { it.status.code + " (receivedByClinic=" + it.status.isReceivedByClinic + ")" }}")
    log("   Clinic acknowledgement cannot happen: no server endpoints exist; sync flag BurundiChwServerSync=false.")
    shot("08_home_after_follow_up") { ChwHomeContent(homeState(), {}, {}, {}) }

    File(outDir, "transcript.txt").writeText(transcript.toString())
  }

  private fun request(
      patient: UUID, occurredAt: Instant, first: BpReading, second: BpReading?, minutes: Long?, signs: Set<DangerSign>, chwId: UUID = chw
  ) = ScreeningRequest(
      patientId = patient, chwUserId = chwId, role = ChwRole.CHW, communityAreaId = null, supervisingFacilityId = clinic,
      occurredAt = occurredAt, today = today, locationType = ScreeningLocationType.HOUSEHOLD,
      consentVersion = "consent-draft-0.1-unapproved", consentGiven = true,
      input = ScreeningInput(first, second, minutes, signs, SpecialPopulation.NONE)
  )
}
