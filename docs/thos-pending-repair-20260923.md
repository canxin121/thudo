# 网上服务大厅「待我处理」修复

> 2026-09-24 更新：真实后端定向验收已通过。下面的「此前验证状态」保留首次接入时的历史记录；最新结果见文末「302 续接修复与真实验收」。

用户明确本次待办是 THU Info 网上服务大厅的「待我处理」。原 THYou 首页和「全部待办」读取网络学堂作业，且完整页复用了最多 5 条的概览摘要；这些结果无法表达 THOS 的审批任务和退回修改事项。本次新增独立的 Rust THOS 读取路径，并将 App 的两个入口接入该路径。

## 参考对照

实际参考目录为 `../thu_reference/thu-info-app`。主要核对文件：

- `packages/thu-info-lib/src/lib/thos-services.ts`：THOS 地址、共享 roaming selector、JSON 请求、分页与字段解析。
- `packages/thu-info-lib/src/models/home/thos-services.ts`：事务和分页模型。
- `packages/thu-info-lib/src/lib/core.ts`：共享 `roam` / `roamingWrapper`。
- `packages/thu-info-lib/__tests__/thos-services.ts`：任务标识、字段别名、分页与失败响应契约。
- `apps/thu-info-app/src/ui/home/thos.tsx`：待办列表合并需要本人操作的在办/退回事项。

| 用途 | THU Info 协议 | THYou 实现 |
| --- | --- | --- |
| 共享门户续接 | selector `56B13DDF68BB3DEA13D98E1E3E776D3E` | 复用当前 Runtime 的 Identity、INFO 和 Cookie jar；不建立第二个登录实现 |
| 服务业务证明 | POST `/fp/fp/formHome/allNum`，JSON `{}` | 必须验证 `zbNum` 和 `AuditSvsNum` 为非负整数；登录页、缺字段和错误封装不能证明成功 |
| 待我处理 | POST `/fp/fp/taskcenter/getDBSXList`，`status: "1"` | 使用参考中的空筛选字段及数值 `pageNum`、`pageSize: 50` |
| 在办事项 | POST `/fp/fp/myserviceapply/getZBSXList` | 完整读取后合并 `BUTSTATUS == "1"` 或 `APPROVE == "1"` 的记录 |
| 去重 | 待办按流程与工作项区分，在办按流程合并 | 保留同一流程的多个待办工作项；已在待办出现的流程不再次加入在办记录 |
| 分页 | 最多 100 页，重复页和总数变化保留不完整状态 | Rust 有界读取；总数不一致、空缺页或重复页不会显示「暂无待办」 |
| 首页路由 | `/fp/view?m=fp#act=fp/formHome` | 续接重定向中只接受此已知首页 fragment，去掉 fragment 后再校验并派发 HTTP |

THOS 请求固定使用 `https://webvpn.tsinghua.edu.cn/https/77726476706e69737468656265737421e4ff4e8f69247b59700f81b9991b2631ca359dd4` 下的三个只读 JSON 接口，Content-Type 与参考一致。门户返回的直连主机仅允许 `https://thos.tsinghua.edu.cn`，由 Rust 映射到该固定 WebVPN 路径。

## 实现与边界

- `rust/src/thos.rs` 负责 HTTP、解析、分页和合并；单个响应最多 4 MiB。网络失败、HTTP 错误、登录失效、业务拒绝、解析异常和路径拒绝均返回明确错误。可选进度缺失或哨兵值保持未知。
- `rust/src/api/runtime_thos.rs` 复用唯一可变 Runtime。读取前要求当前账号的 Identity/INFO 服务证明和同一个 Cookie jar；只有完整成功结果进入 60 秒内存快照，强制刷新会先撤下旧快照。换账号、换 Cookie jar 或完整会话重置时隔离旧状态。
- 先探测已有 THOS 服务会话，仅明确会话失效时允许一次共享门户续接；在 await 前消费尝试标志，取消、失败和未知结果均不会由另一个页面重放。续接后必须重新通过 `allNum` 业务证明。
- 全部请求通过 `CampusHttpTransport::execute_once` 进入统一派发门禁。POST 不自动跟随重定向重放；认证与含一次性参数的导航保持独占，保留统一的 429/503 与 Retry-After 退避，没有新增固定休眠。
- 续接逐跳校验同源、固定映射和 `/fp/` 应用目录。拒绝跨源/跨应用重定向、循环、任意 fragment，以及能够越出 `/fp/` 的编码路径。
- Flutter DTO 仅包含展示字段、哈希标识、完整性、来源和时间；不包含 Cookie、ticket、CSRF、原始流程链接或认证状态对象。桥接由 `flutter_rust_bridge_codegen` 重新生成，并清理过期生成物，没有手工编辑生成文件内容。
- `ThosTodoCard` 独立展示网上服务大厅的加载、错误、数量及首页 5 条预览；「全部」进入 `ThosPendingPage`，展示完整列表、状态、节点、时间和可选进度。学堂/教务概览失败不阻止此卡片展示自己的后端结果。
- Flutter 只做展示边界校验和交互。账号切换时撤下旧结果；被淘汰的异步读取/刷新不得回填，旧刷新也不能解除新一轮刷新的防重复锁。
- 本次只覆盖读取及原生详情展示，不包含审批、提交或撤回操作。已有学术概览的作业协议保留，App 的「待我处理」入口改为独立 THOS 来源。

## 本地验证

所有 Rust 回归均为本地合成 HTTP fixture，通过 `python3 tools/backend_regression.py --case <精确用例名>` 运行；没有运行全量测试套件，也没有重跑已通过项。

- Rust 新增 15 项分批通过：完整分页/字段别名、退回事项合并、空结果证明、变化与重复页、冲突记录、HTTP/登录分类、禁止重放 POST、续接路径、账号/Cookie 绑定、单次续接、缓存/刷新/重置和 App 内验证入口。
- 前 14 项记录对应源码 `f5de2b190581dfad96df528356795f0180a56eda1b0f6fef6a27cd90c47464dd`。最后新增的首页 fragment/编码路径边界用例对应最终源码 `ce28450d092745c4206eab50afc6f91dcec473a5f8a62359d1b3227d2cd7d3e6`；该项第一次遇到 loopback `Network` 失败，原源码单项复跑通过，失败尝试仍保留在台账。
- 当前累计 Rust 台账为 893 passed / 0 failed，包含历史通过记录，不是最终源码的全量重测或真实账号验收。
- Flutter 新增 8 项通过：完整列表与详情、独立首页卡片、错误/不完整状态、经确认的空结果、刷新合并、运行时更换、同一 Runtime 的账号会话失效及 DTO 来源边界。首次两项失败后，仅重跑失败项并执行新增项；其中运行时替换测试改为 Riverpod 可通知依赖变化的 `overrideWithValue`，没有把仅替换 factory 当成实际会话切换。
- 定向 `flutter analyze --no-pub`（包含所有本次修改的 Dart 文件、测试及生成桥接）、`cargo fmt --manifest-path rust/Cargo.toml --all -- --check` 和 `git diff --check` 通过。
- `flutter build macos --debug --no-pub` 和 `codesign --verify --deep --strict` 通过。构建保留了既有 `thyou_core` 尚未迁移 Swift Package Manager 的提示，本次 CocoaPods 构建成功。

产物为 `build/macos/Build/Products/Debug/thyou.app`。脱敏机器记录为 `.local/thos-repair-20260923/verification.json`，构建输出为同目录 `macos-build.log`。

## 此前真实账号验证状态（首次接入时）

本轮没有主动登录、发验证码或派发真实校园验证请求。检查时唯一正在运行的 App 是修复前启动的 PID 59239；没有结束它，也没有启动第二个 Runtime。新构建和签名通过不表示该进程已载入新代码。

已有 App 内 `backend-live-results.json` 更新时间为 2026-09-14，且没有 `thos_pending` 记录。本次线上状态为 `blocked_current_build_authenticated_runtime_unavailable`，历史教务/学堂等成功记录不作为当前 THOS 证据。旧终端进程已经结束，其内存会话不可复用。

Rust 的 App 内只读验证已经支持 `thos_pending`，要求强制读取并得到 `source=live,status=ready,complete=true`；缓存、部分分页和旧台账不计通过。后续验证须在新构建已登录的同一 Runtime 中使用应用容器的 `backend-live-validation.enabled` 机制，并只选择尚未验证的 THOS 及必要失败依赖；结果仅保存到脱敏 `backend-live-results.json`。不能通过重启旧进程后宣称内存会话仍在，也不能为自动化搜集或导出凭证。

## 用户指定的 backend-check 终端验证

随后按用户的终端测试需求，补齐 `backend-check` 的 `thos_pending` 用例。该用例直接调用同一个 Rust `load_thos_pending(true)`，要求实时、完整且无错误的结果；报告只记录成功/失败、请求数和最终待办数量，不写入事项名称、节点、账号或原始标识。

先查看计划，不会登录或访问校园接口：

```sh
cd /Volumes/Rc20/Projects/thyou
./backend-check.command --case thos_pending --plan
```

计划只有 `identity_session` → `portal_bootstrap` → `info_session` → `thos_pending` 四项，不依赖课程、作业、教务或校园网出口状态。

真实执行前用 ⌘Q 退出 App，保持一个真实账号验证进程，然后在自己的交互终端执行：

```sh
./backend-check.command --case thos_pending
```

启动器会检查并构建当前 Rust 版本，再在终端提示登录。账号、密码和验证码均不回显；发送验证码需要用户当次确认。终端使用独立的新内存会话，不导入 App Cookie，也不持久化本次会话。

若这四项全部 `passed`，且本轮 `thos_pending` 为 `verified`，退出码为 0，表示本次大厅待办完整读取通过。`count: 0` 在完整读取通过后可以是真实空列表；部分分页、计数冲突或错误响应不能因此通过。报告位于命令结束时打印的 `.local/backend-check/run-…/report.json` 和 `report.md`。

```sh
# 仅查看最近报告，不登录、不请求校园接口
./backend-check.command --status
```

如需后续手动复验，使用本轮报告的实际路径执行 `--retry-failed <report.json> --plan`，确认仍仅含未通过项及新进程的必要依赖后再执行；已通过的业务项不会重跑。

此入口新增/更新的 4 项 Rust 本地回归已通过，已用实际终端二进制验证定向 `--plan` 输出；没有代替用户执行真实账号登录。测试历史与验证记录保存在 `.local/thos-cli-check-20260923/verification.json`。新增代码只涉及终端验收及测试，没有改变 Flutter 桥接接口。

## 2026-09-24：302 续接修复与真实验收

用户的第一次真实定向报告 `.local/backend-check/run-20260923T124022Z-5d14429b566c4f0f85dab10cdd012189/report.json` 显示：Identity、WebVPN、INFO 均通过；THOS 计数 POST 收到 HTTP 302，只有 1 次 HTTP，旧 reader 将它判为未允许地址。后续通过只记录固定类别的脱敏日志，将服务器选择的目标确认到**已知 WebVPN 身份认证映射内的动态登录表单**。没有保存 Location、查询串、票据或响应正文。

Rust 现在只把该固定映射中 `do/off/ui/auth/login/form/<32 位十六进制 appId>`（可带 `/0`）以及已知门户登录/THOS 应用跳转识别为目标会话失效。读取 POST 不跟随 302，也不向该地址重发；当前 Runtime 仅可对固定 THOS selector 发起一次共享续接，之后必须再次通过 `allNum` 业务计数证明，完整读完待办和在办列表。外域、其他 WebVPN 映射、错误表单形态、编码逃逸和任意 fragment 继续拒绝。`thos_target` 日志字段只接受源码内固定类别，并有单独回归证明原始 Location 不进入日志。

本次新增 7 项命名 Rust fixture 回归，全部通过，覆盖已知首页和动态身份表单的单次续接、业务证明、其他映射拒绝、路径形态分类与日志脱敏。按 `python3 tools/backend_regression.py --case <精确名称>` 只运行新增项；较早通过项未在最终源码重复执行。最终 Rust 源码摘要为 `51babf0e7234f950ae0cf0c50c53583fef966f6866b0ea6ed4c15779e39a7905`，与真实验收报告的构建摘要一致。

最终真实只读报告是 `.local/backend-check/run-20260923T161614Z-b5841a3339064c9daea1c33cb5d879da/report.json`：同一个 Rust Runtime 中 Identity、WebVPN、INFO 和 `thos_pending` 全部 `passed/verified`，命令退出码 0；THOS 用 8 次 HTTP 完成读取，报告待办数量为 0。这里的 0 仅在计数、待办列表和在办列表均完整读取后成立；不是把 302、解析失败或部分分页当成空成功。报告总计 27 次 HTTP。进程退出后本次内存会话不可复用。

`flutter build macos --debug --no-pub` 与 `codesign --verify --deep --strict` 通过；构建产物 `build/macos/Build/Products/Debug/thyou.app` 已启动并确认进程存在。终端的真实验收和 App 的 Rust 后端使用同一份修复源码，但**没有在该新 App 进程中完成登录后的页面验收**；启动和签名结果不能替代 App 内在线验证。脱敏机器记录见 `.local/thos-live-redirect-20260923/verification.json`。
