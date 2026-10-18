# 后端 API 返回值绑定与会话错误复查

项目：`/Volumes/Rc20/Projects/shuimuli`。本轮归档标识：20260918。

## 验收摘要

| 检查项 | 本轮结果 |
|---|---|
| 新增专项回归 | 25 项分批通过 |
| 原实现中先复现、修复后通过的场景 | 16 项；多个场景可对应同一根因，不等于 16 个独立根因 |
| 修复过程中额外发现的防误判问题 | 1 项：304 的 Location 不应当作登录重定向，已修正 |
| 原有通过台账 | 244 条逐项保持不变、未重新执行 |
| 累计专项台账 | 269 passed、0 failed |
| Rust 全目标类型检查 | `cargo check --offline --locked --all-targets` 通过，未执行历史测试或示例 |
| 原生构建/安装 | 仅构建 Rust target，已替换现有 Debug App 的 Rust framework |
| 桥接、签名和受保护二进制 | 核对通过 |
| 真实校园请求和 App 启动 | 均未执行 |

本轮使用 `/Volumes/Rc20/Projects/thu_reference` 的固定源码，不重新拉取上游，也不把固定快照称为当前线上协议的最终证据。25 项是本轮新增测试，269 项是累计记录，不表示本轮重跑了全套测试。

## 1. 图书馆记录必须有一致的标识

原座位、时段、区域和插座解析器均可接受重复 ID。组合座位/插座数据时，插座状态按第一条匹配值选取；如果同一个座位先返回 available、后返回 unavailable，错误会被悄悄隐藏。

现在对规范化记录执行明确的身份一致性检查：完全相同的重复记录只保留一份；相同键对应不同记录时返回 `ConflictingIdentifier`，不随意选择第一份。

键的范围不是一概全局唯一：座位按 `id`、插座按 `seatId`；时段按 `(day, id)`，允许同一时段 ID 在不同日期出现；区域按同一层兄弟节点的 `id` 递归检查，不假定不同层级或不同路径里的 ID 一定不可复用。

检查范围为当前后端已建模的规范化字段。未建模的上游附加字段没有被宣称具有一致性保证。错误不携带完整记录、Cookie 或原始业务响应。

相关实现：`rust/src/library_read.rs` 的 `unique_library_records` 及各集合解析入口。

## 2. 图书馆时段日期与会话上下文不能错配

### 时段日期

旧代码虽然验证完整时间是否合法，却最终只提取 `HH:MM`。因此 `day=2026-09-18` 搭配 `startTime.date=2026-09-17 ...` 也会变成看似有效的 9 月 18 日时段。

现在完整日期时间中的日期必须与该记录的 `day` 一致，再转换为现有分钟级 selector。纯时间字符串仍支持；合法 PHP 小数秒格式和跨日期复用的时段 ID 也保留。没有为没有明确依据的跨夜时段添加猜测规则。

### 座位/插座组合读取

组合 API 的原契约要求两个 reader 使用同一 runtime 的共享 Cookie transport，但实现没有检查，调用者可传入另一套独立 Cookie 上下文。

现在在任何网络请求之前核对共享 Cookie store 的对象身份；不匹配返回 `ForeignSocketContext`。不同业务 origin 仍允许，因为座位与插座本来就是独立服务；限制的是运行时上下文，而不是强行要求 URL 相同。

共享 Cookie store 本身不是额外的账号证明，业务请求仍经过原有来源、路径、参数和响应验证。缺少某个座位的插座记录继续表示 `Unknown`，不会从座位状态推断插座可用。

## 3. 校园卡交易日期必须真实有效并属于查询窗口

原交易解析对 `txdate` 只做非空文本检查，适配器也没有把返回记录与请求起止日期比对。格式错误、不存在的日期，或服务端忽略日期条件返回其他日的交易，都可能被接受。

现在先验证原始日期/时间，再生成原有记录。支持本轮明确覆盖的日期字符串、`YYYY-MM-DD HH:MM:SS`、相同形式的小数秒、无时区的 ISO `T` 分隔形式，以及带明确偏移的 RFC3339；不会把未知格式猜成某个日期。原始控制字符不能通过显示文本的空白归一化被掩盖。

无时区时间按校园本地日解释；RFC3339 先转换到 UTC+8，再判断所属日。公开返回的显示文本不因此被改写。查询起止日均包含在范围内。

每个成功页的记录都必须落在请求窗口。范围外记录整体报错，不本地过滤掉之后继续声称该页完整；否则过滤还可能使满页看起来像尾页，造成错误分页结束。后续页出现日期偏差时，公开运行时也返回错误，不返回前几页冒充完整结果，同时保留未被证明失效的校园卡和 Identity 会话。

金额的分单位和有符号整数契约保持不变：消费负值仍保留，浮点金额、布尔值和溢出整数仍拒绝。本轮没有修改单位或舍入行为。

相关实现：`campus_card_read.rs` 的 `transaction_local_date` 和交易解析；`campus_card_adapter.rs` 的 `read_transactions`。

## 4. 教务考试的登录跳转证据不再丢失

共享 transport 会阻止跨来源或不安全映射的自动跳转，并把响应和 Location 留给服务适配器判断。考试页面和单课程考试读取在构造自己的响应结构时丢弃了 Location，因此被拦截的登录跳转只剩一个普通 302，失去了明确会话错误。

现在在丢弃 Location 之前识别真正的 HTTP 跳转状态和已知登录路径，返回 `RegistrarClientError::LoginExpired`。不跟随该登录目标，不重发原请求，也不自动重新认证。

登录路径识别与其他教务读取共用，包含已确认的 `j_acegi_login.do` 边界。普通服务维护跳转不被当作登录；503 仍是服务错误。实现过程中新增的检查曾把所有 3xx 都视为跳转，额外控制测试发现 304 的误判，现已限定为 301/302/303/307/308。该问题单独记录，不算原实现中的缺陷。

相关实现：`registrar_client.rs` 的考试读取、响应捕获和登录跳转辅助函数。

## 5. 考试认证错误必须到达公开运行时，且不能误伤合法页面

`RegistrarExamError::AuthenticationRequired` 原来被 `CampusLiveDataSource` 转成普通响应错误，导致明确的 401/403 或登录页面也不会让公开 `load_exams` 清除教务会话。

现在该类型映射为 `ServiceError::SessionExpired { Registrar }`。公开 API 遇到明确认证失败，仅撤销 Registrar，保留 Identity；普通 503 保留教务会话，后续用户显式读取合法考试表仍可成功。

核查这条传播链时，还发现旧 HTML 分类器仅凭整段正文包含 `webvpn`、`i_user` 等词就认定登录失效。合法页面的导航、脚本模板和注释可能含这些词，因此不能把这样的字符串命中升级为注销会话的依据。

现在分类先排除注释、script/style 内容，识别实际表单中的成对凭证字段（包含 legacy 的 `j_username`/`j_password`），或可见的明确失效提示/独立登录标题。合法考试表附带 WebVPN 帮助导航、脚本中的字段名或注释中的 expiry 文本不会单独触发登录失效。

这些检查没有放宽考试表的固定九列表头、字段、来源、路径、query、HTTP 状态和 content-type 契约；研究生考试仍保持未接入，不拿本科接口替代。

相关实现：`campus_live.rs::map_registrar_error`、`registrar_exam.rs::verified_exam_body_looks_like_login`。

## 新增测试范围

25 个确切用例和源码摘要在 `source-verification.json` 中。覆盖范围包括：

- 图书馆四类集合的冲突和完全重复记录、嵌套区域、跨日期时段键、时间日期不一致、纯时间兼容、不同 Cookie 上下文零请求拒绝、共享上下文与 Unknown 插座状态。
- 交易非法日期/时间、控制字符、闰日、明确时区转换、查询日期包含边界、范围外记录、后续页日期偏差不返回部分成功，以及整数金额边界。
- 两个考试读取入口的阻断登录跳转、非登录跳转/503、304 防误判、公开运行时失效传播、503 后显式恢复、合法导航/脚本/注释不触发错误登出。

有一次新 helper 的参数补丁匹配到了另一处函数签名，编译器发现后已纠正；编译失败没有执行测试，也没有计为测试成功或产品缺陷。全部过程日志保留。

## 对其他后端 API 的本轮边界

| 服务 | 本轮证据与限制 |
|---|---|
| ID / WebVPN / 主与服务验证码 | 核对既有共享 transport 和会话规则；未改动前轮认证生产实现，不重跑历史通过项 |
| Learn 课程/作业/公告 | 固定参考版本与先前修复保留；本轮没有声称重新在线验证课程数据 |
| 教务成绩/课表 | 共用登录跳转辅助边界检查；没有改变成绩/课表请求语义或扩大研究生考试能力 |
| INFO | 保留前轮文章 ID 和服务证明约束；没有请求真实文章 |
| 校园卡 | 本轮新增交易日期完整性与查询窗口绑定验证 |
| 图书馆 | 本轮新增标识、日期和 Cookie 上下文校验 |
| 教室/电费/TUNet/USEREG | 生产代码保持前轮状态；随全部 Rust 目标类型检查，但没有重复执行其历史测试或真实业务请求 |

固定参考中主要使用 `thu-info-app/packages/thu-info-lib/src/lib/library.ts`、`card.ts` 及其 endpoint 常量，并核对教务源码边界。`thu-info-app` 提交为 `1dd651b331d2401caa016e141ad12d00ca5375e6`；另外三份参考的完整 SHA 保存在机器报告。没有复制参考源码、品牌或账户配置。

## 原生交付与回滚

新框架已安装到现有调试包：

```text
/Volumes/Rc20/Projects/shuimuli/build/macos/Build/Products/Debug/shuimuli.app
```

| 验收项 | 结果 |
|---|---|
| 架构 | arm64 |
| 既有非 Rust 导出符号 | 3,713 / 3,713 保留 |
| Rust/Dart FRB 内容哈希 | `-189388060`，一致 |
| framework 加载 | 成功，仅调用无校园副作用的桥接哈希函数 |
| Dart/Flutter 受保护二进制 | 替换前后 SHA-256 一致 |
| framework 与整体 App 签名 | ad-hoc，deep + strict 验证通过 |
| 源码与实际安装框架的构建记录 | 匹配 |
| App 启动/真实校园请求 | 未执行 |

只构建 `shuimuli_core`，使用离线 Cargo 和此前确认的命令行 `MACOSX_DEPLOYMENT_TARGET=12.0`。没有修改项目部署配置或全局 Xcode 组件，不声称这个 Debug 构建已验证兼容 macOS 10.15。现有 CoreDevice/CoreSimulator 警告和未使用代码警告仍在日志中；构建和全目标类型检查退出码均为 0。

原框架、主可执行文件和签名资源已备份，安装流程有失败回滚；实际结果是 `installed_and_verified`。

## 审计材料与未完成的线上验证

目录：`.local/backend-api-audit4-20260918/`。

`before/`、`before-sha256.json`、`regression-before.json` 是本轮起点；`baseline.log`、`fix-pass1.log`、`fix-pass2.log`、`controls.log` 保存分批过程。逐用例最终日志及不可变历史仍在 `.local/backend-regression/`。

`source-verification.json`、`source-changes.patch` 保存精确变更与新用例；`all-targets-check.*`、`native-build-result.json`、`native-abi-check.json`、`native-integration.json`、`verification-summary.json` 保存最终编译、安装和验收。实际时间采用这些记录中的 UTC 时间。

本轮没有读取真实凭证、导出 Cookie/ticket/CSRF、自动发送验证码或执行支付、预约、选退课、挂失、断网等操作。测试数据均为合成，网络仅访问 loopback。

本轮能确认的是列出的本地失败场景已修复、专项测试和全目标类型检查通过、新框架已安装。不能据此宣称当前账号所有接口在线可用，或服务器返回了事务一致快照。线上验收仍需在新 App 的同一个 Rust runtime 中完成交互登录，对尚未通过的服务执行只读、串行、限流检查。
