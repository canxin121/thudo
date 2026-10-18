# 网络学堂课程资料下载（2026-09-24）

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

对照 `../thu_reference/thu-learn-lib/src/urls.ts` 的 `LEARN_FILE_DOWNLOAD` 和参考 CLI 的 CSRF 参数，Shuimuli 现在可从课程资料列表选择保存位置下载单份资料。Flutter 只负责调用系统保存面板、显示等待与明确错误；原始文件 ID、固定学生/教师路径、CSRF、Cookie、账号及课程绑定均保留在 Rust。下载复用当前已证明的 Learn 会话与统一 `CampusHttpTransport`，不建立第二个登录 Runtime，也不直接调用 reqwest `send` / `execute`。

Rust 在每次下载前重新读取当前账号的真实课程资料列表，以课程绑定的不透明选择器找回原始文件 ID；课程、账号、共享 Cookie jar 与 Learn CSRF 任一证据不符即停止。响应必须来自原始固定地址，拒绝重定向、登录 HTML、JSON 包装与无内容结果；正文采用流式上限 512 MB。保存时先在用户所选目录创建私有临时文件，全部读取并确认后才以不覆盖既有文件的硬链接提交；失败清理临时文件。macOS Debug 与 Release 沙盒均加入用户选定文件读写权限。CLI 的 `learn_file_download` 使用相同的下载读取链，但将正文送入空接收器，不在本机保存校园文件。

新增 6 条 Rust 定向 fixture 回归覆盖固定路由与绑定 CSRF、外服务 CSRF/登录页拒绝、保存原子性及不覆盖、重定向/伪装 HTML 拒绝和失败清理、Runtime 账号/课程/选择器绑定、CLI 依赖计划；均通过本地定向回归。新增 4 条 Flutter 定向测试覆盖保存位置与建议文件名、用户取消、错误重试、跨课程或空成功 DTO 拒绝；`flutter analyze --no-pub` 对修改文件通过。桥接由官方生成器重新生成，未手改生成文件。`git diff --check`、entitlements `plutil -lint`、macOS Debug 构建及严格签名检查通过；`cargo fmt --check` 仍会指出生成的 FRB 文件格式，与业务源码无关，手写 Rust 修改文件已单独 rustfmt。

真实只读报告为 `.local/backend-check/run-20260924T001018Z-a7d58564a87b4581998e5558af57a151/report.json`：Identity、WebVPN、Learn 会话、课程列表和新增下载项 5/5 本轮 `passed/verified`，退出码 0；首门课程首份资料下载响应读取 3 次 HTTP，未持久化正文。报告 Rust 摘要 `f145b26d960a2bfb2d5e0678f64729a139ed7aec0a21cc44bb6ca811aef24183` 与验收后当前 Rust 源码一致。进程退出后内存会话不可复用。该报告证明首份真实资料的二进制读取；没有证明全部课程/文件类型、512 MB 上限的线上边界或 App 中保存面板与实际写入。新 Debug App 已启动、进程和窗口存在，但本次无法可靠操作其 Flutter 内容，因此未把启动当成登录后的页面验收。

后续应在新 App 已登录的同一 Rust Runtime 中实际选择课程资料并保存一份用户愿意保留的文件，核对文件内容、已存在目标的错误以及刷新后的状态。按用户目标继续补讨论、问卷、优秀作业、教务培养计划、图书馆馆藏/借阅等参考库已有的只读能力；它们不能由这次下载验收替代。
