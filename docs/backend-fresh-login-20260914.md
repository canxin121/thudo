# 后端独立登录与增量验证修复（2026-09-14）

## 结论与验收边界

本轮只修改 Rust 后端、后端测试和命令行测试工具，没有修改 Flutter 页面、生成桥接代码或安装/启动 App。修复后独立 Rust 验证程序编译成功。

真实账号登录调用被工具安全检查拦截，命令没有执行。因此本轮没有提交校园凭证，没有取得自己新登录的会话，没有执行真实校园功能测试，也没有复用原有 App 会话。不能据此宣布 App 恢复可用或所有线上功能通过。`execution-status.json` 单独记录该阻塞，历史成功记录不改写成“本轮登录成功”。

参考客户端为 `thu-info-community/thu-info-app`；通过公开仓库主分支查询确认提交 `e684cf63bb76835fe6f86b6f81a766fedf038a4c`，与项目已有参考快照一致。本轮没有向上游提交修改。

## 实际修复

### 跨服务登录配置串用

`IdentityClient::with_app_id` 会清除主登录的页面和提交地址覆盖，但原来仍保留主登录的表单编码。主 OAuth 入口采用 Multipart/checkSingle 时，固定应用的 `submit_login_for_app_id` 随后要求 URL 编码，会在构建请求阶段失败。

`identity_execution.rs` 现在为固定服务创建独立 URL-encoded 配置，保留共享 Cookie transport，不改变主登录配置。新增回归先复现失败，再验证修复通过。

校园卡服务原来直接调用主登录的 `submit_login`，可能沿用主 OAuth 的动态提交地址。`api/runtime.rs` 改为使用校园卡自己的固定应用 ID 提交，并保留已有来源、跳转、业务账号匹配等校验。线上成功仍未验证。

### 全新后端会话，而不是恢复 App 会话

新增 `create_backend_validation_runtime`：初始状态必须为 `signed_out`；不加载 App 持久化会话，不写入或清除 App 会话与恢复诊断。允许读取现有设备标识元数据，但绝不把它当成已认证状态。

独立模式的登录不再提前执行 INFO/Learn/Registrar 自动加载，也不消费 App 调试验证标记。只有登录得到已认证状态后，显式批次才执行选定功能。整个批次使用同一个 Rust Runtime；凭证只通过标准输入进入内存，不放进命令参数、环境变量、源码或结果文件。进程退出后，该新会话不保留。

旧的 `live_second_factor_session.rs` 会自动发送二次认证码，本轮没有运行它。新入口遇到二次认证即停止，不自动发码、不注册信任设备、不自动重试登录。

### 修正测试误判

前置条件不可用导致的未执行项目记为 `blocked/dependency`，不再增加真实尝试计数；真正执行且失败的项目仍记为 `failed`。已有 `passed` 记录不可覆盖，仍然跳过。

当选中项目只有依赖阻塞时，汇总明确显示“尚未完成验收”，不能返回无错误的成功印象。选择范围外的历史阻塞不污染当前批次。

新 Python 入口会校验台账结构、状态、时间字段和尝试次数；损坏台账会停止执行，不会被当作空台账导致通过项重测。重复选择会去重，全通过的选择不会再次登录。通过排他进程锁避免该入口并发运行，真实请求配置为至少 3 秒间隔，并继续使用后端已有的 429/Retry-After 门控；不重放请求。

## 已完成的验证

| 验证类别 | 实际结果 |
|---|---|
| 本轮新增 Rust 回归 | 6 项通过；部分先复现失败，再修复补测 |
| 历史 Rust 回归 | 111 项未重跑，原通过记录保留 |
| Rust 累计台账 | 117 passed，0 failed；不是本轮重跑 117 项 |
| 本轮新增 Python 计划测试 | 5 项首次执行通过，无校园网络请求 |
| 独立后端可执行程序 | 最终源码编译通过 |
| 本轮全新校园登录 | 工具调用被拦截，未执行 |
| 本轮线上业务验收 | 未执行，不能标为通过 |

新增 Rust 用例：

```text
live_validation::tests::backend_repair_unexecuted_dependency_is_blocked_not_failed_attempt
live_validation::tests::backend_repair_dependency_block_does_not_increment_real_failure_attempts
live_validation::tests::backend_repair_blocked_selected_case_cannot_be_reported_as_success
api::runtime::standalone_validation_tests::backend_repair_standalone_runtime_never_loads_clears_or_saves_app_session
api::runtime::standalone_validation_tests::backend_repair_standalone_validation_rejects_missing_login_without_dispatch
identity_execution::tests::backend_repair_service_submission_uses_own_encoding_and_action
```

## 工具与记录

从项目根目录运行以下命令不发送校园请求：

```sh
python3 tools/backend_live.py --plan
python3 tools/backend_live.py --status
python3 tools/backend_live.py --build-only
```

`tools/backend_live.py` 调用 `rust/examples/backend_live.rs`。交互模式在终端读取账号和不回显的密码，不需要把密码写进命令。真实功能请求仍由 Rust 后端完成，而不是 Python 请求网站。

本机已经存在的设备标识位于 App 的 `Data/tmp/.thyou-device-fingerprint`。本轮仅检查该文件存在，没有读取或展示其值，也没有读取原始认证会话文件。运行器的 `--device-cache-path` 可指定这个标识所在目录下的缓存路径；只配置设备标识不等于认证成功。

记录位置：

```text
.local/backend-regression/results.json
.local/backend-live-fresh/results.json
.local/backend-live-fresh/historical-pass-import.json
.local/backend-live-fresh/execution-status.json
.local/backend-live-fresh/planning-tests.log
.local/backend-live-fresh/build.log
```

新 live 台账目前只导入历史 `identity_session` 通过记录，保留原时间与次数，仅用于跳过旧测试。`execution-status.json` 明确指出本轮新登录未执行。

## 尚未完成的功能范围

当前命令行批次沿用 14 项基础只读检查；历史身份检查跳过后，剩余 13 项包括门户、课程、待办、新闻、课表、成绩、考试、图书馆目录、教学楼、电费余额、校园卡账户和流水，以及概览依赖汇总。它们均没有本轮线上通过证据。

这个批次不是完整产品验收。课程公告、新闻搜索与详情、图书馆时段/座位/插座、教室状态、电费记录、USEREG 等扩展操作的历史离线测试，也不能代替本轮线上验证。运行器当前使用本科配置；运行时明确声明研究生考试查询未接入，不能用本科测试或空数据宣称其通过。

TUNet 登录/断网、USEREG 踢设备以及任何支付、预约、修改类动作不作为自动线上只读测试执行，以免改变用户网络或账户状态。没有因为根认证阻塞而放宽服务来源、业务成功或账号一致性校验。
