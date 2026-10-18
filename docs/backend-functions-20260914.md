# 后端功能继续修复：传输、会话复用与课表数据（2026-09-14）

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

## 本轮起点

开始时 regression ledger 为 73 passed、0 failed；这些记录不重跑、不改写。App 当时未运行。允许的恢复诊断为 restored，最新门户失败为 portal_identity_target_password_form（2026-09-14T06:55:28Z）；独立校园卡此前为 campus_card_session_unconfirmed。下游均为 prerequisite unavailable，不能把它们理解为已经读取了课程、成绩或流水。

本轮继续阅读本地固定提交的 THUInfo core.ts、schedule.ts、models/schedule/schedule.ts、card.ts 和 constants/strings.ts。参考提交 e684cf63bb76835fe6f86b6f81a766fedf038a4c。重新查询 GitHub API 遇到 403 rate limit，本轮没有据此声称核实了更新的提交，也没有反复请求 API。

## 已离线复现的六个问题

1. CookieStore 0.22.0 的 matches/get_request_values 迭代不会按 Cookie 路径长度排序。Shuimuli 原样拼接可能把宽路径同名 Cookie 放在具体服务 Cookie 前面。合成 fixture 使用多层路径，复现实际无序结果。修复在原域名、路径、Secure、有效期匹配后按路径长度降序排列，不合并同名 Cookie，不修改 Cookie 的所属域，也不读取任何真实 Cookie。
2. establish_service_session 原来在检查 Learn/Registrar 等已有证明之前无条件调用门户认证。已证明的 Learn、Registrar，以及 INFO 已建立时的依赖服务现在复用自己的能力，门户失效不能阻止这些仍有效的服务。新的 Runtime 入口集成用例检查该路径不会发起门户请求。
3. 课表缺少服务端 ID 时，原去重键只使用标题和开始时间，误删不同教室的同名课程。新键包含完整的事件字段；真实服务端 ID 仍优先，完全相同记录仍去重。参考 THUInfo 按名称、地点、类别区分安排的语义。
4. RFC3339 时间原来直接丢掉偏移，再按北京时间解释，改变真实时间甚至日期。现在先转换到校园时区后提取墙上时间；服务端未附时区的已有本地时间语义不变。
5. 显式提供的无效结束日期被默默替换成开始日。现在报解析失败，不返回一个虚构时间范围；合法跨午夜日期保持正确。
6. Overview 的课程请求失败后仍调用 todo provider，而后者可能再次获取课程并进入多课程、多状态查询。现在在课程根请求失败时停止待办依赖，独立教务课表仍可聚合。

上述六个用例均先在修复前执行并失败，失败历史保留在 regression ledger。修复后的结果另以最终台账为准，不把编译成功当作测试通过。

## 同批边界修复

正常 Overview 现在像受控 live 批次一样复用本次已经证明的课程响应，将其通过 Rust trait 传入 LearnTodoSource。克隆只替换请求内的课程输入，复用原 transport 和绑定 CSRF；不持久化课程内容，不建立全局数据缓存。

门户建立失败在当前 Runtime 中短暂保留 60 秒，多个功能页面复用同一固定错误，不连续触发同一认证链。Identity 绑定仍先检查；用户显式登录或重置会话清除该临时状态。它不替代 request_gate，也不会自动重试 POST。

校园卡证明错误改为有限、固定的阶段代码，区分网络、HTTP、被拒绝的 Cookie、账号不匹配、响应缺少账号、加密格式和来源路径问题。只影响对应校园卡会话，不清空其他仍有效服务。真实数据从不进入诊断台账。

## 课表显示契约

追加从本地模拟的真实教务 JSONP 接口、Registrar 解析、独立教务 Runtime、Overview 聚合一直到 CampusOverviewFacadeDto 的集成检查。使用与公开参考相同的 nr/nq/kssj/jssj/dd/fl/jsxm 字段，断言当天课程、UTC 时间、地点和教师说明准确地进入 Flutter 已消费的 DTO；同时确认未触发 Learn 请求。这不是用户账号的课表线上验收，也不伪造 App 数据。

Flutter/Dart 源码和生成桥接代码保持不动。当前课表视图直接消费 todaySchedule，读取失败与空课表必须继续区分。

## 安全与可追溯性

所有离线用例均按当时的定向方式运行，fixture 会话目录隔离；历史 passed 用例未重复执行。源码前态、ABI/Dart 指纹、测试台账前态和构建资料放在 `.local/thuinfo-functions-20260914/`。当前 Rust 回归工具与说明归 TsinghuaKit 管理，见 [后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

本轮不读取或导出真实会话文件，只允许 App 自己的 Rust Runtime 恢复。所有真实调用必须经过原有 CampusHttpTransport/request_gate，至少 2 秒间隔，串行，并遵守 429/503 Retry-After。

## 外部依据

RFC 6265 section 5.4（https://httpwg.org/specs/rfc6265.html）推荐长路径 Cookie 先于短路径；安装的 cookie_store 0.22.0 源码是本轮直接检查对象。

chrono DateTime::with_timezone 文档（https://docs.rs/chrono/latest/chrono/struct.DateTime.html）说明换时区保留同一时刻；不能以 naive_local 直接丢弃服务端时区。

THUInfo 源码仓库：https://github.com/thu-info-community/thu-info-app 。本轮使用上述固定提交的本地源文件，不访问第三方 App 的凭据。

## 最终结果

待追加实际回归、原生构建和一次恢复会话验证结果。源码修改不等于所有线上服务恢复。
