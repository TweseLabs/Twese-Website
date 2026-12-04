package org.simple.clinic.chw.referral

import com.google.common.truth.Truth.assertThat
import org.junit.Test
import org.simple.clinic.chw.ChwTestData
import org.simple.clinic.patient.SyncStatus
import java.time.Instant
import java.util.UUID

class ReferralDispositionTest {

  private val received = ChwTestData.referral(UUID.randomUUID(), status = ReferralStatus.RECEIVED).copy(syncStatus = SyncStatus.DONE)
  private val now = Instant.parse("2026-12-04T10:00:00Z")

  @Test
  fun `clinician acceptance is saved as pending upload with a new updatedAt`() {
    val result = ReferralDisposition.apply(received, ReferralStatus.ACCEPTED, ReferralActor.CLINICIAN, null, now) as ReferralDisposition.Result.Updated

    assertThat(result.referral.status).isEqualTo(ReferralStatus.ACCEPTED)
    assertThat(result.referral.syncStatus).isEqualTo(SyncStatus.PENDING)
    assertThat(result.referral.timestamps.updatedAt).isEqualTo(now)
  }

  @Test
  fun `a CHW cannot accept, and a role without an actor cannot change anything`() {
    assertThat(ReferralDisposition.apply(received, ReferralStatus.ACCEPTED, ReferralActor.CHW, null, now)).isInstanceOf(ReferralDisposition.Result.Denied::class.java)
    assertThat(ReferralDisposition.apply(received, ReferralStatus.ACCEPTED, null, null, now)).isInstanceOf(ReferralDisposition.Result.Denied::class.java)
  }

  @Test
  fun `completion needs an outcome and keeps it`() {
    val accepted = received.copy(status = ReferralStatus.ACCEPTED)

    assertThat(ReferralDisposition.apply(accepted, ReferralStatus.COMPLETED, ReferralActor.CLINICIAN, null, now)).isInstanceOf(ReferralDisposition.Result.Denied::class.java)
    val done = ReferralDisposition.apply(accepted, ReferralStatus.COMPLETED, ReferralActor.CLINICIAN, "htn_confirmed", now) as ReferralDisposition.Result.Updated
    assertThat(done.referral.outcomeCode).isEqualTo("htn_confirmed")
  }
}
