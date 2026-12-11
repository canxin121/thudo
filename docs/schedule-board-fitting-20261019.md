# 课表铺满窗口与单行日期表头（2026-10-19）

## 这轮发现的问题

课表板的高度固定按“自然高度”绘制（14 个节次 × 64px 加课间与首尾行，约 1116px），窗口能装下完整一天时也会照旧撑高，于是每节课下方留下大片空白，整块板还要靠垂直滚动才能看完。日期表头把星期和日期上下叠成两行，进一步占掉了时间轴的高度。

## 铺满窗口的适配

`schedule_layout.dart` 新增三件事，渲染层只按算出的比例缩放，不改变分钟到纵向坐标的映射：

- `ScheduleAxisType.forPeriodHeight`：由节次行高推导节次号、时间字号和行内边距，行变矮时字号随之变小；`showsStart` / `showsEnd` 决定该行是否还有位置显示开始、结束时间。
- `scheduleMinimumPeriodHeight`：适配的下限，取自然行高的 `scheduleMinimumPeriodRatio`（0.42）与最小字号下节次号所需高度的较大者。开始/结束时间不计入下限，因为它们会先被 `showsStart` / `showsEnd` 去掉。
- `ScheduleBoardLayout.scaled` 与 `fitScheduleBoardScale`：窗口足够时保持自然行高；不够时所有行按同一比例缩小；缩到下限仍放不下时保留垂直滚动，不把时间轴压成不可读的数字列表。

`semester_schedule_page.dart` 的 `_ScheduleGrid` 在 `LayoutBuilder` 里减去表头（含“全天”行）占用的高度，用剩余高度求缩放比例，课程块的最小高度也随比例收缩，避免矮行里的课程互相压住。表头高度由 `_scheduleHeaderMetrics` 统一给出，栅格与冻结表头用同一份数字，适配才按时间轴实际可用高度计算。整块板放得下时不再显示滚动条拇指。

## 单行日期表头

`_DayHeader` 由“星期在上、日期在下”的两行改成一行：星期与日期并排，表头高度因此从 58/50 降到 38/32。日期保留窗口宽度装得下的最完整形式——宽列显示 `10/19`，窄列显示日号 `19`，再窄只留星期，不做省略号截断（`1…` 这类结果既看不出日期也不省空间）。宽度用 `TextPainter` 按当前文字缩放实测，只有轻微超出时才交给 `FittedBox` 等比缩小，超出过多就直接不显示日期。

## 验证

离线定向用例：`test/schedule/semester_schedule_page_test.dart` 新增三项，覆盖“正常桌面窗口整天可见且 `maxScrollExtent == 0`”、“矮窗口保留下限并继续可滚动”，以及“表头星期与日期同一行（1280px 显示 `9/14`、390px 显示 `14`）”；`test/schedule/schedule_layout_test.dart` 新增三项覆盖自然高度保持、等比缩放与下限滚动。`flutter test test/schedule test/experience/clean_workspace_render_test.dart test/experience/schedule_library_revision_test.dart test/experience/schedule_time_edges_test.dart test/learn/homework_deadlines_revision_test.dart` 通过；`flutter analyze --no-pub lib` 与 `dart format` 无问题。

运行中的应用（macOS，`flutter run -d macos`）经热重启后查看：窗口内 14 个节次、午间/晚间分隔与 24:00 全部可见，课程块贴合真实时段，表头为单行且七天都显示完整日期。合成数据渲染图另见 `.local/flutter-schedule-previews/semester-schedule-desktop.png` 与 `semester-schedule-phone.png`。

本轮只改 Flutter 布局与表头排版：没有新增请求、没有改变 Rust 侧的课表读取、缓存或时区语义，也没有改动桥接文件。真实账号线上验收仍以 TsinghuaKit 的后端验收流程为准。
