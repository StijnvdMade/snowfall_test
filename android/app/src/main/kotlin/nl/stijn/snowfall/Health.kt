package nl.stijn.snowfall

import android.content.Context
import android.health.connect.*
import android.health.connect.datatypes.DataOrigin
import android.health.connect.datatypes.HeartRateRecord
import android.os.OutcomeReceiver
import java.time.Instant
import java.util.concurrent.Executor

class Health(context: Context, private val executor: Executor) {
    private val manager = context.getSystemService(HealthConnectManager::class.java)

    fun read(
        start: Long,
        end: Long,
        complete: (Map<Long, Int>) -> Unit,
        failed: (Exception) -> Unit,
    ) {
        val samples = sortedMapOf<Long, Int>()
        val range =
            TimeInstantRangeFilter.Builder()
                .setStartTime(Instant.ofEpochMilli(start))
                .setEndTime(Instant.ofEpochMilli(end + 1))
                .build()
        fun page(token: Long?) {
            try {
                val query =
                    ReadRecordsRequestUsingFilters.Builder(HeartRateRecord::class.java)
                        .setTimeRangeFilter(range)
                        .addDataOrigins(
                            DataOrigin.Builder()
                                .setPackageName("com.sec.android.app.shealth")
                                .build()
                        )
                if (token != null) query.setPageToken(token)
                checkNotNull(manager) { "Health Connect niet beschikbaar" }
                    .readRecords(
                        query.build(),
                        executor,
                        object :
                            OutcomeReceiver<
                                ReadRecordsResponse<HeartRateRecord>,
                                HealthConnectException,
                            > {
                            override fun onError(error: HealthConnectException) = failed(error)

                            override fun onResult(result: ReadRecordsResponse<HeartRateRecord>) {
                                for (record in result.records) for (s in record.samples) {
                                    val t = s.time.toEpochMilli()
                                    if (t in start..end) samples[t] = s.beatsPerMinute.toInt()
                                }
                                if (result.nextPageToken == -1L) complete(samples)
                                else page(result.nextPageToken)
                            }
                        },
                    )
            } catch (e: Exception) {
                failed(e)
            }
        }
        page(null)
    }
}
