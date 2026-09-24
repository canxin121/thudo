# THYou 工作规则

业务逻辑、HTTP、Cookie、认证、服务会话、解析、缓存和测试限流属于 Rust 后端。Flutter 只负责显示和高层交互；不得用前端假数据、吞错或修改错误提示来伪装修复后端失败。

真实账号验证必须只读、单进程、共享一个 Rust Runtime；登录、验证码与可变会话操作保持互斥串行。允许与 Flutter 一致的有界并发入队/依赖调度和后端内部独立数据源并发；所有实际请求仍经过 Rust `CampusHttpTransport` 的统一节流入口，禁止复制 Runtime 或并发重登做压测。不要绕过 transport 直接调用 reqwest `send` / `execute`。不要重复登录、自动重发验证码或自动重放结果不明确的一次性认证请求。已通过的测试不重复执行，只执行新增或失败项。

macOS Debug 的真实账号验证优先在 Flutter 已登录的同一 Rust runtime 内执行，通过应用容器中的 `backend-live-validation.enabled` 启用。只持久化脱敏的 `backend-live-results.json`；不要为了自动化测试建立助手可读取的密码、Cookie、ticket 或 CSRF 仓库。一次登录内每个共享服务 handoff 最多主动重试一次，依赖项失败后不要由多个功能重复触发同一认证链。

本轮后端回归使用 `python3 tools/backend_regression.py`，状态查看使用 `--status`。先读取 `.local/backend-regression/results.json` 及 `docs/backend-repair-20260913.md`，不要默认运行整个 Flutter/Rust 测试套件。历史通过记录不能冒充当前真实账号线上验证结果。

凭证不得输出到终端、聊天、Git、测试台账或 Flutter DTO。未保存的内存会话在进程退出后不能声称仍可复用。真实会话不可用时保留已有工作，明确记录线上验证阻塞，不猜测账号信息，也不从无关浏览器或全盘临时文件中搜索凭证。

生成的桥接文件不手工编辑。代码改动必须保留严格的账号绑定、来源/路径白名单、服务证明和明确错误，不能把网络或解析失败当成成功的空结果。

正常 App/终端读取不得恢复无依据的固定 2/3 秒休眠。统一门禁使用有界读取派发（最多 4 个等待响应头），认证提交和一次性导航保持独占；收到 429/503 与 Retry-After 必须保留退避，不能为了提速绕过。THYOU_REQUEST_INTERVAL_MS 只作为用户显式选择的诊断节奏，不由启动器隐式写入。
