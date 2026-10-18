# 网络学堂课程作业只读列表与详情（2026-09-24）

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

对照本地 `../thu_reference/thu-learn-lib/src/urls.ts` 和 `src/index.ts`：学生作业列表分别来自待提交、已提交、已批改三个固定 POST；详情页面是固定 `/f/wlxt/kczy/zy/student/viewCj` GET，作业说明是固定 `/b/wlxt/kczy/zy/student/detail` POST。参考库的提交、修改、下载、预览等请求不属于此次只读读取。

Rust 使用当前账号已证明的 Learn 会话、共享 Cookie jar、服务绑定 `_csrf` 和当前 Runtime 的真实课程列表读取三个作业状态。只有完整成功的三份列表才能生成 App 作业列表；服务失败、字段缺失、记录冲突和单次 500 条上限都明确报错。缓存课程 ID 不能授权新作业读取：若当前 Runtime 缺少真实课程记录，会先重读实时课程列表。Flutter 只接收随机、五分钟有效的作业选择器和标题、状态、时间；原始 `xszyid`、`zyid`、CSRF、业务 URL 不过桥。切换账号、Cookie jar、刷新课程/作业列表或 Learn 会话失效后，旧选择器失效。

打开一项详情时，Rust 只对列表中有原始详情 ID 的事项发起两个固定只读请求。页面提取参考答案、提交内容和四类附件的名称/大小；JSON 成功包中的 `msg` 作为作业说明。上述内容统一转为纯文本，附件仅显示元数据，不暴露下载/预览地址，也不执行提交。重定向、登录页、非 200、缺少固定页面结构、失败 JSON 或异常字段都不转为空详情。App 的课程卡片增加“课程作业”入口，提供加载、空态、失败重试、详情和返回列表。

新增的定向本地回归验证固定 GET/POST、共享 CSRF、外国 CSRF/登录页阻断、账号及课程选择、原始 ID 不过桥、缓存课程不足以授权实时作业、账号/Cookie 切换使选择器失效、无样本时终端不报通过。Rust 7 项新增回归与 Flutter 3 项页面/DTO 测试通过；定向 Flutter analyze、Rust/终端编译、`git diff --check`、离线依赖计划、macOS Debug 构建及严格签名校验通过。历史依赖计划仅列出 Identity、WebVPN、Learn 会话、课程列表、作业列表和首条可读作业详情六项，没有校园请求。

定向真实报告 `.local/backend-check/run-20260923T211517Z-46b3350b7e624a9c9f9395634375dac9/report.json` 中，课程列表有 9 门、首门课程的三个作业列表完整读取通过且为 0 条；详情因无选择器记为 `unverified/no_homework_selector`、0 次 HTTP。该进程已退出，不能复用会话。

为避免首门空课程阻断详情验收，终端 `learn_homework_detail` 在已读取首门课程后，按实时课程证明顺序最多再查十一门，找到首个带详情 ID 的作业就停止并在同一 Runtime 读取；每门的三个列表都要求完整成功，无法找到时仍记为未验证。两个 loopback fixture 覆盖“首门空、第二门有可读作业”与“两门均空”。

首次跨课程真实验收在第二门课程的“待提交”列表以 `learn_homework_format` 失败。后续仅记录固定码的脱敏事件证明：响应是 JSON，失败字段是截止时间，值属于 **13 位数字**。这与参考库 `new Date(h.jzsj)` 可处理的 Unix 毫秒时间戳一致。Rust 现在严格接受恰好 13 位 ASCII 毫秒值并转换为 UTC 绝对时间；10 位秒值、其他长度和无效值仍不猜测。新增解析 fixture 与脱敏日志白名单 fixture 通过，失败报告均保持原样。

最终定向真实报告 `.local/backend-check/run-20260923T213821Z-a76dc52e3a064ecdae5ae93a18e73a3b/report.json` 在同一新进程中完成 Identity、WebVPN、Learn、课程列表、首门课程列表及**后续课程的一条真实作业详情**，6 项全部 `passed/verified`，退出码 0；详情用 5 次 HTTP，返回附件数为 0。该报告的 Rust 构建摘要为 `87d4af0155f903d7c9104e52125d0318bf8b23c1d3fd02fc869aea802e2698bd`。首门课仍为空，不能把它说成有作业；本次也未证明非空附件或 App 页面显示。最新 macOS Debug App 已构建并通过严格签名校验，但尚未在已登录 App 中打开课程作业。所有终端进程退出后内存会话不可复用。
