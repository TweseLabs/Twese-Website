package org.simple.clinic.chw.e2e

import android.app.Application
import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onRoot
import androidx.room.Room
import com.github.takahirom.roborazzi.captureRoboImage
import com.google.common.truth.Truth.assertThat
import com.squareup.moshi.Moshi
import okhttp3.OkHttpClient
import org.json.JSONObject
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.simple.clinic.AppDatabase
import org.simple.clinic.R
import org.simple.clinic.chw.AssignmentStatus
import org.simple.clinic.chw.ChwRepository
import org.simple.clinic.chw.ScreeningLocationType
import org.simple.clinic.chw.access.ChwRole
import org.simple.clinic.chw.access.ChwSession
import org.simple.clinic.chw.patient.ChwPatientContent
import org.simple.clinic.chw.patient.ChwPatientHistory
import org.simple.clinic.chw.patient.ChwPatientState
import org.simple.clinic.chw.referral.Referral
import org.simple.clinic.chw.referral.ReferralDisposition
import org.simple.clinic.chw.referral.ReferralStateMachine
import org.simple.clinic.chw.referral.ReferralStatus
import org.simple.clinic.chw.screening.BpReading
import org.simple.clinic.chw.screening.DangerSign
import org.simple.clinic.chw.screening.PlanResult
import org.simple.clinic.chw.screening.ScreeningClassifier
import org.simple.clinic.chw.screening.ScreeningInput
import org.simple.clinic.chw.screening.ScreeningPlanner
import org.simple.clinic.chw.screening.ScreeningProtocol
import org.simple.clinic.chw.screening.ScreeningRequest
import org.simple.clinic.chw.screening.SpecialPopulation
import org.simple.clinic.chw.sync.ChwSync
import org.simple.clinic.chw.sync.ChwSyncApi
import org.simple.clinic.common.ui.theme.SimpleTheme
import org.simple.clinic.patient.SyncStatus
import org.simple.clinic.questionnaire.component.BaseComponentData
import org.simple.clinic.sync.SyncConfig
import org.simple.clinic.sync.SyncInterval
import org.simple.clinic.util.moshi.InstantMoshiAdapter
import org.simple.clinic.util.moshi.LocalDateMoshiAdapter
import org.simple.clinic.util.moshi.UuidMoshiAdapter
import retrofit2.Retrofit
import retrofit2.converter.moshi.MoshiConverterFactory
import java.io.File
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.util.UUID

/**
 * End-to-end: the app's real Room database, ChwSync and Retrofit API talking HTTP to a real
 * running Burundi simple-server (burundi-chw-server/) seeded with SYNTHETIC data by
 * script/burundi_e2e_seed.rb. Two simulated phones: a CHW's and a clinician's.
 *
 * Skipped unless a server is supplied:
 *   ./gradlew :app:testQaDebugUnitTest --tests "*ChwReferralServerSyncE2ETest" \
 *     -PburundiE2eConfig=/path/e2e.json -PburundiE2eBaseUrl=http://127.0.0.1:3100/api/
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], application = Application::class, qualifiers = "w411dp-h1400dp-xhdpi")
class ChwReferralServerSyncE2ETest {

  @get:Rule
  val compose = createAndroidComposeRule<ComponentActivity>()

  private val configPath: String? = System.getProperty("burundi.e2e.config")
  private val baseUrl: String = System.getProperty("burundi.e2e.baseUrl") ?: "http://127.0.0.1:3100/api/"
  private val outDir = File("build/outputs/burundi-e2e").apply { mkdirs() }
  private val transcript = StringBuilder()
  private val databases = mutableListOf<AppDatabase>()

  private fun log(line: String) {
    transcript.appendLine(line)
    println(line)
  }

  private class Phone(val name: String, val db: AppDatabase, val session: ChwSession, val sync: ChwSync) {
    val repo = ChwRepository(db)
    fun referral(id: UUID): Referral = db.chwReferralDao().getOne(id)!!
  }

  private fun phone(name: String, userId: String, token: String, facilityId: String): Phone {
    val context: Context = RuntimeEnvironment.getApplication()
    val db = Room.inMemoryDatabaseBuilder(context, AppDatabase::class.java)
        .addTypeConverter(BaseComponentData.RoomTypeConverter(Moshi.Builder().build()))
        .allowMainThreadQueries()
        .build()
    databases += db
    val prefs = context.getSharedPreferences("e2e-$name", Context.MODE_PRIVATE).apply { edit().clear().commit() }
    val http = OkHttpClient.Builder()
        .addInterceptor { chain ->
          chain.proceed(chain.request().newBuilder()
              .header("X-USER-ID", userId)
              .header("X-FACILITY-ID", facilityId)
              .header("Authorization", "Bearer $token")
              .build())
        }
        .build()
    val moshi = Moshi.Builder().add(InstantMoshiAdapter()).add(LocalDateMoshiAdapter()).add(UuidMoshiAdapter()).build()
    val api = Retrofit.Builder().baseUrl(baseUrl).client(http).addConverterFactory(MoshiConverterFactory.create(moshi)).build()
        .create(ChwSyncApi::class.java)
    val session = ChwSession(prefs)
    val config = SyncConfig(SyncInterval(Duration.ofMinutes(15), Duration.ofMinutes(5)), pullBatchSize = 100, pushBatchSize = 50, name = "e2e")
    return Phone(name, db, session, ChwSync(db, api, prefs, config, session))
  }

  @After
  fun tearDown() {
    databases.forEach { it.close() }
  }

  @Test
  fun referral_round_trip_between_chw_phone_server_and_clinician_phone() {
    assumeTrue("No -PburundiE2eConfig given; skipping live-server test", configPath != null)
    val cfg = JSONObject(File(configPath!!).readText())
    val facilityId = cfg.getString("facility_id")
    val patientId = UUID.fromString(cfg.getString("patient_id"))
    val chwId = cfg.getJSONObject("chw").getString("id")
    val clinicianId = cfg.getJSONObject("clinician").getString("id")

    val chwPhone = phone("chw", chwId, cfg.getJSONObject("chw").getString("access_token"), facilityId)
    val clinicPhone = phone("clinician", clinicianId, cfg.getJSONObject("clinician").getString("access_token"), facilityId)

    log("=== Live referral sync: Android ChwSync <-> Burundi simple-server at $baseUrl (synthetic data) ===")

    // 1. CHW screens offline.
    val plan = (ScreeningPlanner(ScreeningClassifier(ScreeningProtocol.DRAFT_UNAPPROVED)) { UUID.randomUUID() }.plan(
        ScreeningRequest(
            patientId = patientId, chwUserId = UUID.fromString(chwId), role = ChwRole.CHW, communityAreaId = null,
            supervisingFacilityId = UUID.fromString(facilityId), occurredAt = Instant.now(), today = LocalDate.now(),
            locationType = ScreeningLocationType.HOUSEHOLD, consentVersion = "consent-draft-0.1-unapproved", consentGiven = true,
            input = ScreeningInput(BpReading(186, 114), BpReading(182, 110), 3, setOf(DangerSign.CHEST_PAIN), SpecialPopulation.NONE)
        ), emptyList(), emptyList()
    ) as PlanResult.Planned).plan
    chwPhone.repo.saveScreening(plan)
    val referralId = plan.referral!!.id
    log("1. CHW phone (offline): screening saved -> ${plan.episode.outcome.code}; referral $referralId status=${chwPhone.referral(referralId).status.code}, sync=${chwPhone.referral(referralId).syncStatus}")
    assertThat(chwPhone.referral(referralId).status).isEqualTo(ReferralStatus.SUBMITTED_PENDING_SYNC)

    // 2. CHW phone comes online: push, then pull.
    chwPhone.sync.push()
    log("2. CHW phone push -> referral sync=${chwPhone.referral(referralId).syncStatus}, screening sync=${chwPhone.db.screeningEpisodeDao().getOne(plan.episode.id)!!.syncStatus}")
    assertThat(chwPhone.referral(referralId).syncStatus).isEqualTo(SyncStatus.DONE)

    chwPhone.sync.pull()
    val assignment = chwPhone.repo.currentAssignmentsForPatient(patientId).single()
    log("3. CHW phone pull -> role from server=${chwPhone.session.role().code}; referral status=${chwPhone.referral(referralId).status.code} (receivedByClinic=${chwPhone.referral(referralId).status.isReceivedByClinic}); patient assignment=${assignment.status.code}")
    assertThat(chwPhone.session.isRoleFromServer()).isTrue()
    assertThat(chwPhone.session.role()).isEqualTo(ChwRole.CHW)
    assertThat(chwPhone.referral(referralId).status).isEqualTo(ReferralStatus.RECEIVED)
    assertThat(assignment.status).isEqualTo(AssignmentStatus.ACTIVE)

    // 3. Clinician phone receives it and accepts.
    clinicPhone.sync.pull()
    log("4. Clinician phone pull -> role=${clinicPhone.session.role().code}; sees referral status=${clinicPhone.referral(referralId).status.code}, priority=${clinicPhone.referral(referralId).priority.code}")
    assertThat(clinicPhone.referral(referralId).status).isEqualTo(ReferralStatus.RECEIVED)

    disposition(clinicPhone, referralId, ReferralStatus.ACCEPTED, null)
    clinicPhone.sync.push(); clinicPhone.sync.pull()
    val accepted = clinicPhone.referral(referralId)
    log("5. Clinician accepts -> server status=${accepted.status.code}, acknowledgedAt=${accepted.acknowledgedAt != null}, clinician=${accepted.clinicianUserId}")
    assertThat(accepted.status).isEqualTo(ReferralStatus.ACCEPTED)
    assertThat(accepted.acknowledgedAt).isNotNull()

    disposition(clinicPhone, referralId, ReferralStatus.COMPLETED, "htn_confirmed_treatment_started")
    clinicPhone.sync.push(); clinicPhone.sync.pull()
    log("6. Clinician completes with outcome -> server status=${clinicPhone.referral(referralId).status.code}, completedAt=${clinicPhone.referral(referralId).completedAt != null}")

    // 4. CHW phone sees the outcome.
    chwPhone.sync.pull()
    val final = chwPhone.referral(referralId)
    log("7. CHW phone pull -> referral status=${final.status.code}, outcome=${final.outcomeCode}, receivedByClinic=${final.status.isReceivedByClinic}")
    assertThat(final.status).isEqualTo(ReferralStatus.COMPLETED)
    assertThat(final.outcomeCode).isEqualTo("htn_confirmed_treatment_started")

    // 5. Retry is idempotent.
    chwPhone.db.chwReferralDao().save(listOf(chwPhone.referral(referralId).copy(syncStatus = SyncStatus.PENDING)))
    chwPhone.sync.push(); chwPhone.sync.pull()
    log("8. CHW phone re-sends the same referral (retry) -> sync=${chwPhone.referral(referralId).syncStatus}, status still ${chwPhone.referral(referralId).status.code}")
    assertThat(chwPhone.referral(referralId).status).isEqualTo(ReferralStatus.COMPLETED)

    // 6. Server enforcement: a tampered CHW phone tries to close the referral itself.
    val sneaky = chwPhone.referral(referralId)
    val otherPlan = (ScreeningPlanner(ScreeningClassifier(ScreeningProtocol.DRAFT_UNAPPROVED)) { UUID.randomUUID() }.plan(
        ScreeningRequest(patientId, UUID.fromString(chwId), ChwRole.CHW, null, UUID.fromString(facilityId), Instant.now(), LocalDate.now(),
            ScreeningLocationType.HOUSEHOLD, "consent-draft-0.1-unapproved", true,
            ScreeningInput(BpReading(150, 95), BpReading(148, 94), 3, setOf(DangerSign.NONE), SpecialPopulation.NONE)),
        chwPhone.repo.currentAssignmentsForPatient(patientId), chwPhone.repo.openTasksForPatient(patientId)
    ) as PlanResult.Planned).plan
    chwPhone.repo.saveScreening(otherPlan)
    chwPhone.sync.push(); chwPhone.sync.pull()
    val second = otherPlan.referral!!.id
    chwPhone.db.chwReferralDao().save(listOf(chwPhone.referral(second).copy(status = ReferralStatus.ACCEPTED, syncStatus = SyncStatus.PENDING,
        timestamps = chwPhone.referral(second).timestamps.copy(updatedAt = Instant.now()))))
    chwPhone.sync.push()
    log("9. Tampered CHW phone pushes 'accepted' on a second referral -> server rejects; local sync=${chwPhone.referral(second).syncStatus}")
    assertThat(chwPhone.referral(second).syncStatus).isEqualTo(SyncStatus.INVALID)
    clinicPhone.sync.pull()
    log("   Server copy of that referral (seen by clinician) is still ${clinicPhone.referral(second).status.code}")
    assertThat(clinicPhone.referral(second).status).isEqualTo(ReferralStatus.RECEIVED)
    assertThat(sneaky.status).isEqualTo(ReferralStatus.COMPLETED)

    // Render the CHW's patient view from the synced local database.
    val state = ChwPatientState(
        patientName = "Synthetic Person A", myUserId = UUID.fromString(chwId), role = chwPhone.session.role(),
        assignments = chwPhone.repo.currentAssignmentsForPatient(patientId),
        history = ChwPatientHistory.merge(listOf(chwPhone.db.screeningEpisodeDao().getOne(plan.episode.id)!!, chwPhone.db.screeningEpisodeDao().getOne(otherPlan.episode.id)!!), emptyList(), emptyList()),
        referrals = listOf(chwPhone.referral(referralId)),
        openTasks = chwPhone.repo.openTasksForPatient(patientId)
    )
    compose.activity.setTheme(R.style.Theme_Simple)
    compose.setContent { SimpleTheme { ChwPatientContent(state, {}, {}, {}) } }
    compose.onRoot().captureRoboImage(File(outDir, "chw_patient_after_live_sync.png").path)
    log("   [screenshot] chw_patient_after_live_sync.png")

    File(outDir, "transcript.txt").writeText(transcript.toString())
  }

  private fun disposition(phone: Phone, id: UUID, to: ReferralStatus, outcome: String?) {
    val result = ReferralDisposition.apply(phone.referral(id), to, ReferralStateMachine.actorFor(phone.session.role()), outcome, Instant.now())
    assertThat(result).isInstanceOf(ReferralDisposition.Result.Updated::class.java)
    phone.repo.saveReferral((result as ReferralDisposition.Result.Updated).referral)
  }
}
