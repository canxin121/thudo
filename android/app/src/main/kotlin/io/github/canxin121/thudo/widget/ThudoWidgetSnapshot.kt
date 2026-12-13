package io.github.canxin121.thudo.widget

import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

data class ThudoWidgetConfig(
    val themeStyle: String = THEME_SYSTEM,
    val accentPreset: String = ACCENT_PURPLE,
    val density: String = DENSITY_STANDARD,
    val backgroundOpacity: Int = 100,
    val hideSensitiveAmounts: Boolean = false,
    val showCourseLocation: Boolean = true,
    val showTomorrowPreview: Boolean = true,
    val showSyncTimestamp: Boolean = true,
    val showRefreshButton: Boolean = true,
    val ddlUrgentHours: Int = 24,
    val electricityLowThreshold: Double = 20.0,
    val campusCardLowThreshold: Double = 30.0,
    val campusStatusSlots: List<String> = DEFAULT_CAMPUS_SLOTS,
    val quickLaunchTargets: List<String> = DEFAULT_QUICK_LAUNCH_TARGETS,
) {
    companion object {
        const val THEME_SYSTEM = "system"
        const val THEME_LIGHT = "light"
        const val THEME_DARK = "dark"
        const val THEME_TSINGHUA_PURPLE = "tsinghua_purple"
        const val THEME_HIGH_CONTRAST = "high_contrast"

        const val ACCENT_PURPLE = "purple"
        const val ACCENT_CYAN = "cyan"
        const val ACCENT_GREEN = "green"
        const val ACCENT_AMBER = "amber"
        const val ACCENT_SLATE = "slate"

        const val DENSITY_COMPACT = "compact"
        const val DENSITY_STANDARD = "standard"
        const val DENSITY_RELAXED = "relaxed"

        val DEFAULT_CAMPUS_SLOTS = listOf("electricity", "campus_card", "library", "tunet")
        val DEFAULT_QUICK_LAUNCH_TARGETS = listOf("library", "classrooms", "laundry", "electricity")
    }
}

data class ThudoWidgetSnapshot(
    val version: Int,
    val generatedAtMs: Long,
    val authState: String,
    val accountLabel: String?,
    val semesterLabel: String?,
    val currentWeek: Int?,
    val weekCount: Int?,
    val semesterFirstDayMs: Long?,
    val semesterLastDayMs: Long?,
    val config: ThudoWidgetConfig,
    val schedule: ScheduleSection?,
    val todos: TodosSection?,
    val campusStatus: CampusStatusSection?,
    val laundry: LaundrySection?,
    val tunet: TunetSection?,
    val learnUpdates: LearnUpdatesSection?,
) {
    val isAuthenticated: Boolean
        get() = authState == AUTH_AUTHENTICATED

    companion object {
        const val WIDGETS_KIT_PREFS = "WidgetsKitPreferences"
        const val SNAPSHOT_PREF_KEY = "thudo_widget_snapshot_v1"

        const val AUTH_AUTHENTICATED = "authenticated"
        const val AUTH_EXPIRED = "expired"
        const val AUTH_SIGNED_OUT = "signed_out"
        const val AUTH_SECOND_FACTOR = "second_factor"

        fun fromPreferences(widgetData: SharedPreferences): ThudoWidgetSnapshot? {
            val raw = widgetData.getString(SNAPSHOT_PREF_KEY, null)?.trim()
            if (raw.isNullOrEmpty()) return null
            return parse(raw)
        }

        fun parse(rawJson: String): ThudoWidgetSnapshot? {
            return try {
                val root = JSONObject(rawJson)
                ThudoWidgetSnapshot(
                    version = root.optInt("version", 1),
                    generatedAtMs = root.optLong("generatedAtMs", 0L),
                    authState = root.optStringOrNull("authState") ?: AUTH_SIGNED_OUT,
                    accountLabel = root.optStringOrNull("accountLabel"),
                    semesterLabel = root.optStringOrNull("semesterLabel"),
                    currentWeek = root.optIntOrNull("currentWeek"),
                    weekCount = root.optIntOrNull("weekCount"),
                    semesterFirstDayMs = root.optLongOrNull("semesterFirstDayMs"),
                    semesterLastDayMs = root.optLongOrNull("semesterLastDayMs"),
                    config = root.optJSONObject("config")?.let { parseConfig(it) } ?: ThudoWidgetConfig(),
                    schedule = root.optJSONObject("schedule")?.let { parseSchedule(it) },
                    todos = root.optJSONObject("todos")?.let { parseTodos(it) },
                    campusStatus = root.optJSONObject("campusStatus")?.let { parseCampusStatus(it) },
                    laundry = root.optJSONObject("laundry")?.let { parseLaundry(it) },
                    tunet = root.optJSONObject("tunet")?.let { parseTunet(it) },
                    learnUpdates = root.optJSONObject("learnUpdates")?.let { parseLearnUpdates(it) },
                )
            } catch (_: Exception) {
                null
            }
        }

        private fun parseConfig(obj: JSONObject): ThudoWidgetConfig {
            val rawOpacity = obj.optInt("backgroundOpacity", 100)
            val normalizedOpacity = when {
                rawOpacity <= 80 -> 80
                rawOpacity <= 90 -> 90
                else -> 100
            }
            val slots = parseStringList(obj.optJSONArray("campusStatusSlots"))
                .ifEmpty { ThudoWidgetConfig.DEFAULT_CAMPUS_SLOTS }
            val quickTargets = parseStringList(obj.optJSONArray("quickLaunchTargets"))
                .ifEmpty { ThudoWidgetConfig.DEFAULT_QUICK_LAUNCH_TARGETS }

            return ThudoWidgetConfig(
                themeStyle = obj.optStringOrNull("themeStyle") ?: ThudoWidgetConfig.THEME_SYSTEM,
                accentPreset = obj.optStringOrNull("accentPreset") ?: ThudoWidgetConfig.ACCENT_PURPLE,
                density = obj.optStringOrNull("density") ?: ThudoWidgetConfig.DENSITY_STANDARD,
                backgroundOpacity = normalizedOpacity,
                hideSensitiveAmounts = obj.optBoolean("hideSensitiveAmounts", false),
                showCourseLocation = obj.optBoolean("showCourseLocation", true),
                showTomorrowPreview = obj.optBoolean("showTomorrowPreview", true),
                showSyncTimestamp = obj.optBoolean("showSyncTimestamp", true),
                showRefreshButton = obj.optBoolean("showRefreshButton", true),
                ddlUrgentHours = obj.optInt("ddlUrgentHours", 24).coerceAtLeast(1),
                electricityLowThreshold = obj.optDoubleOrNull("electricityLowThreshold") ?: 20.0,
                campusCardLowThreshold = obj.optDoubleOrNull("campusCardLowThreshold") ?: 30.0,
                campusStatusSlots = slots,
                quickLaunchTargets = quickTargets,
            )
        }

        private fun parseStringList(array: JSONArray?): List<String> {
            if (array == null) return emptyList()
            val result = ArrayList<String>(array.length())
            for (i in 0 until array.length()) {
                val value = array.optString(i, "").trim()
                if (value.isNotEmpty() && value != "null") {
                    result.add(value)
                }
            }
            return result
        }

        private fun parseSchedule(obj: JSONObject): ScheduleSection {
            val eventsArray = obj.optJSONArray("events") ?: JSONArray()
            val events = ArrayList<ScheduleEventItem>(eventsArray.length())
            for (i in 0 until eventsArray.length()) {
                val item = eventsArray.optJSONObject(i) ?: continue
                val title = item.optStringOrNull("title") ?: continue
                val startsAtMs = item.optLong("startsAtMs", 0L)
                val endsAtMs = item.optLong("endsAtMs", 0L)
                if (startsAtMs <= 0L || endsAtMs <= 0L) continue
                events.add(
                    ScheduleEventItem(
                        id = item.optStringOrNull("id") ?: "$startsAtMs-$i",
                        title = title,
                        location = item.optStringOrNull("location").orEmpty(),
                        kind = item.optStringOrNull("kind").orEmpty(),
                        startsAtMs = startsAtMs,
                        endsAtMs = endsAtMs,
                        startLabel = item.optStringOrNull("startLabel").orEmpty(),
                        endLabel = item.optStringOrNull("endLabel").orEmpty(),
                        accentHex = item.optStringOrNull("accentHex"),
                    )
                )
            }
            return ScheduleSection(
                fetchedAtMs = obj.optLong("fetchedAtMs", 0L),
                staleAfterSec = obj.optLong("staleAfterSec", 0L),
                source = obj.optStringOrNull("source"),
                events = events,
            )
        }

        private fun parseTodos(obj: JSONObject): TodosSection {
            val itemsArray = obj.optJSONArray("items") ?: JSONArray()
            val items = ArrayList<TodoItem>(itemsArray.length())
            for (i in 0 until itemsArray.length()) {
                val item = itemsArray.optJSONObject(i) ?: continue
                val title = item.optStringOrNull("title") ?: continue
                items.add(
                    TodoItem(
                        title = title,
                        dueLabel = item.optStringOrNull("dueLabel").orEmpty(),
                        dueAtMs = item.optLongOrNull("dueAtMs"),
                        description = item.optStringOrNull("description").orEmpty(),
                        isCompleted = item.optBoolean("isCompleted", false),
                    )
                )
            }
            return TodosSection(
                fetchedAtMs = obj.optLong("fetchedAtMs", 0L),
                staleAfterSec = obj.optLong("staleAfterSec", 0L),
                source = obj.optStringOrNull("source"),
                pendingCount = obj.optInt("pendingCount", items.count { !it.isCompleted }),
                items = items,
            )
        }

        private fun parseCampusStatus(obj: JSONObject): CampusStatusSection {
            val bookingObj = obj.optJSONObject("libraryBooking")
            val booking = bookingObj?.let { b ->
                val title = b.optStringOrNull("title")
                val startsAtMs = b.optLong("startsAtMs", 0L)
                val endsAtMs = b.optLong("endsAtMs", 0L)
                if (title != null && startsAtMs > 0L && endsAtMs > 0L) {
                    LibraryBookingItem(
                        title = title,
                        status = b.optStringOrNull("status").orEmpty(),
                        startsAtMs = startsAtMs,
                        endsAtMs = endsAtMs,
                        checkInDeadlineMs = b.optLongOrNull("checkInDeadlineMs"),
                    )
                } else {
                    null
                }
            }
            val cardBalanceNum = obj.optDoubleOrNull("campusCardBalanceNum")
                ?: obj.optDoubleOrNull("campusCardBalance")
            val elecRemainNum = obj.optDoubleOrNull("electricityRemainNum")
                ?: obj.optDoubleOrNull("electricityRemain")
            return CampusStatusSection(
                fetchedAtMs = obj.optLong("fetchedAtMs", 0L),
                staleAfterSec = obj.optLong("staleAfterSec", 0L),
                campusCardBalance = cardBalanceNum,
                campusCardBalanceNum = cardBalanceNum,
                campusCardUpdatedAtMs = obj.optLongOrNull("campusCardUpdatedAtMs"),
                electricityRemain = elecRemainNum,
                electricityRemainNum = elecRemainNum,
                electricityLow = obj.optBoolean("electricityLow", false),
                electricityUpdatedAtMs = obj.optLongOrNull("electricityUpdatedAtMs"),
                libraryBooking = booking,
                thosPendingCount = obj.optIntOrNull("thosPendingCount"),
                thosUpdatedAtMs = obj.optLongOrNull("thosUpdatedAtMs"),
            )
        }

        private fun parseLaundry(obj: JSONObject): LaundrySection {
            return LaundrySection(
                fetchedAtMs = obj.optLong("fetchedAtMs", 0L),
                staleAfterSec = obj.optLong("staleAfterSec", 900L),
                source = obj.optStringOrNull("source"),
                buildingName = obj.optStringOrNull("buildingName"),
                freeWashers = obj.optInt("freeWashers", 0),
                totalWashers = obj.optInt("totalWashers", 0),
                freeDryers = obj.optInt("freeDryers", 0),
                totalDryers = obj.optInt("totalDryers", 0),
                soonestFreeMinutes = obj.optIntOrNull("soonestFreeMinutes"),
            )
        }

        private fun parseTunet(obj: JSONObject): TunetSection {
            return TunetSection(
                fetchedAtMs = obj.optLong("fetchedAtMs", 0L),
                staleAfterSec = obj.optLong("staleAfterSec", 3600L),
                source = obj.optStringOrNull("source"),
                usedGb = obj.optDoubleOrNull("usedGb"),
                freeQuotaGb = obj.optDoubleOrNull("freeQuotaGb"),
                balanceYuan = obj.optDoubleOrNull("balanceYuan"),
                onlineDevices = obj.optIntOrNull("onlineDevices"),
            )
        }

        private fun parseLearnUpdates(obj: JSONObject): LearnUpdatesSection {
            val itemsArray = obj.optJSONArray("items") ?: JSONArray()
            val items = ArrayList<LearnUpdateItem>(itemsArray.length())
            for (i in 0 until itemsArray.length()) {
                val item = itemsArray.optJSONObject(i) ?: continue
                val title = item.optStringOrNull("title") ?: continue
                items.add(
                    LearnUpdateItem(
                        id = item.optStringOrNull("id") ?: "learn-$i",
                        courseName = item.optStringOrNull("courseName").orEmpty(),
                        title = title,
                        kind = item.optStringOrNull("kind").orEmpty(),
                        publishedAtMs = item.optLongOrNull("publishedAtMs"),
                    )
                )
            }
            return LearnUpdatesSection(
                fetchedAtMs = obj.optLong("fetchedAtMs", 0L),
                staleAfterSec = obj.optLong("staleAfterSec", 7200L),
                source = obj.optStringOrNull("source"),
                unreadCount = obj.optInt("unreadCount", items.size),
                items = items,
            )
        }

        private fun JSONObject.optStringOrNull(key: String): String? {
            if (!has(key) || isNull(key)) return null
            val value = optString(key, "").trim()
            return if (value.isEmpty() || value == "null") null else value
        }

        private fun JSONObject.optIntOrNull(key: String): Int? {
            if (!has(key) || isNull(key)) return null
            return try {
                getInt(key)
            } catch (_: Exception) {
                null
            }
        }

        private fun JSONObject.optLongOrNull(key: String): Long? {
            if (!has(key) || isNull(key)) return null
            return try {
                getLong(key)
            } catch (_: Exception) {
                null
            }
        }

        private fun JSONObject.optDoubleOrNull(key: String): Double? {
            if (!has(key) || isNull(key)) return null
            return try {
                val value = getDouble(key)
                if (value.isNaN() || value.isInfinite()) null else value
            } catch (_: Exception) {
                optString(key, "").trim().toDoubleOrNull()?.takeIf { !it.isNaN() && !it.isInfinite() }
            }
        }
    }
}

data class ScheduleSection(
    val fetchedAtMs: Long,
    val staleAfterSec: Long,
    val source: String?,
    val events: List<ScheduleEventItem>,
)

data class ScheduleEventItem(
    val id: String,
    val title: String,
    val location: String,
    val kind: String,
    val startsAtMs: Long,
    val endsAtMs: Long,
    val startLabel: String,
    val endLabel: String,
    val accentHex: String?,
) {
    val isExam: Boolean
        get() = kind.equals("exam", ignoreCase = true) ||
            kind.contains("exam", ignoreCase = true) ||
            kind.contains("考试")
}

data class TodosSection(
    val fetchedAtMs: Long,
    val staleAfterSec: Long,
    val source: String?,
    val pendingCount: Int,
    val items: List<TodoItem>,
)

data class TodoItem(
    val title: String,
    val dueLabel: String,
    val dueAtMs: Long?,
    val description: String,
    val isCompleted: Boolean,
)

data class CampusStatusSection(
    val fetchedAtMs: Long,
    val staleAfterSec: Long,
    val campusCardBalance: Double?,
    val campusCardBalanceNum: Double?,
    val campusCardUpdatedAtMs: Long?,
    val electricityRemain: Double?,
    val electricityRemainNum: Double?,
    val electricityLow: Boolean,
    val electricityUpdatedAtMs: Long?,
    val libraryBooking: LibraryBookingItem?,
    val thosPendingCount: Int?,
    val thosUpdatedAtMs: Long?,
) {
    val effectiveCampusCardBalance: Double?
        get() = campusCardBalanceNum ?: campusCardBalance

    val effectiveElectricityRemain: Double?
        get() = electricityRemainNum ?: electricityRemain

    fun isElectricityLow(config: ThudoWidgetConfig): Boolean {
        val remain = effectiveElectricityRemain
        return if (remain != null) {
            remain < config.electricityLowThreshold
        } else {
            electricityLow
        }
    }

    fun isCampusCardLow(config: ThudoWidgetConfig): Boolean {
        val balance = effectiveCampusCardBalance ?: return false
        return balance < config.campusCardLowThreshold
    }
}

data class LibraryBookingItem(
    val title: String,
    val status: String,
    val startsAtMs: Long,
    val endsAtMs: Long,
    val checkInDeadlineMs: Long?,
)

data class LaundrySection(
    val fetchedAtMs: Long,
    val staleAfterSec: Long,
    val source: String?,
    val buildingName: String?,
    val freeWashers: Int,
    val totalWashers: Int,
    val freeDryers: Int,
    val totalDryers: Int,
    val soonestFreeMinutes: Int?,
)

data class TunetSection(
    val fetchedAtMs: Long,
    val staleAfterSec: Long,
    val source: String?,
    val usedGb: Double?,
    val freeQuotaGb: Double?,
    val balanceYuan: Double?,
    val onlineDevices: Int?,
)

data class LearnUpdatesSection(
    val fetchedAtMs: Long,
    val staleAfterSec: Long,
    val source: String?,
    val unreadCount: Int,
    val items: List<LearnUpdateItem>,
)

data class LearnUpdateItem(
    val id: String,
    val courseName: String,
    val title: String,
    val kind: String,
    val publishedAtMs: Long?,
)
