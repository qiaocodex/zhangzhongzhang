package com.ledgerinhand.ledger_in_hand

/** PRD 3.3.3：14 种小组件规格，与 Dart 端 kWidgetSizes 保持一致。 */
data class WidgetSpec(val columns: Int, val rows: Int) {
    val id: String get() = "${columns}x$rows"

    /** 列表型内容在该规格下最多展示的行数。 */
    val rowCapacity: Int
        get() = when {
            rows <= 1 -> 0
            rows == 2 -> if (columns >= 5) 2 else 1
            rows == 3 -> if (columns <= 2) 2 else 3
            else -> 4
        }

    val showProgress: Boolean get() = rows >= 2
}

object WidgetSpecs {
    val all: List<WidgetSpec> = listOf(
        WidgetSpec(2, 2), WidgetSpec(3, 2), WidgetSpec(4, 2), WidgetSpec(5, 2),
        WidgetSpec(2, 3), WidgetSpec(3, 3), WidgetSpec(4, 3), WidgetSpec(5, 3),
        WidgetSpec(2, 4), WidgetSpec(3, 4), WidgetSpec(4, 4), WidgetSpec(5, 4),
        WidgetSpec(4, 1), WidgetSpec(5, 1),
    )

    /** Android 网格经验换算：cells = (dp + 30) / 70。 */
    fun fromSize(minWidthDp: Int, minHeightDp: Int): WidgetSpec {
        val widthCells = ((minWidthDp + 30) / 70).coerceIn(2, 5)
        val heightCells = ((minHeightDp + 30) / 70).coerceIn(1, 4)
        return fromCells(widthCells, heightCells)
    }

    fun fromCells(widthCells: Int, heightCells: Int): WidgetSpec {
        return all.minByOrNull { spec ->
            val distance = kotlin.math.abs(spec.columns - widthCells) +
                kotlin.math.abs(spec.rows - heightCells)
            // 距离相同时优先更大的规格，避免内容被过度裁剪。
            distance * 100 - (spec.columns + spec.rows)
        } ?: WidgetSpec(2, 2)
    }
}
