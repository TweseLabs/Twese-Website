package org.simple.clinic.chw.referral

import org.simple.clinic.patient.SyncStatus
import java.time.Instant

/**
 * Applies a referral status change on the device, validated by [ReferralStateMachine].
 * The result is saved as PENDING and pushed; the server validates the same transition again
 * and is authoritative (it stamps acknowledged/completed times and the clinician id).
 */
object ReferralDisposition {

  sealed interface Result {
    data class Updated(val referral: Referral) : Result
    data class Denied(val reason: String) : Result
  }

  fun apply(referral: Referral, to: ReferralStatus, actor: ReferralActor?, outcomeCode: String?, now: Instant): Result {
    if (actor == null) return Result.Denied("This role may not change referrals")
    return when (val t = ReferralStateMachine.transition(referral.status, to, actor, outcomeCode)) {
      is TransitionResult.Denied -> Result.Denied(t.reason)
      is TransitionResult.Allowed -> Result.Updated(referral.copy(
          status = to,
          outcomeCode = outcomeCode ?: referral.outcomeCode,
          timestamps = referral.timestamps.copy(updatedAt = now),
          syncStatus = SyncStatus.PENDING
      ))
    }
  }
}
