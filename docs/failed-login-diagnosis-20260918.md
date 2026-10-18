# 2026-09-18 真实登录失败诊断

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

## 实际证据

用户运行目录：`.local/backend-check/run-20260918T063710Z-834226f780754c63bac0a57370aab7ef/`。

该轮共 5 次 HTTP 请求：统一认证 4 次（WebVPN GET、OAuth 中转 GET、Identity 登录页 GET、一次 Identity POST），另有一次独立的 TUNet 状态 GET。没有自动重登或密码 POST 重放。

Identity POST 返回 HTTP 200，本地记录 `login_failed`，保留了登录表单，未观察到票据、二次认证标识或 Cookie 更新；最终公共错误转换为 `credentials_rejected`。其余校园业务检查因认证依赖失败而未执行，不能把这些阻塞项解释为已经各自请求失败。

原始脱敏日志没有失败的具体 reason/source/marker，仅有宽泛分类；原始 HTML 和凭证本来就不应保存。因此不能从本轮记录反推真实账号密码是否输入错误、是否遇到图形验证码，或到底命中了哪个失败字段。原真实报告与事件日志未被修改。

## 已证实并修正的误报

`public_error` 原先把所有包含 `login failed` 的错误转成“用户名或密码错误”，包括 `CaptchaRequired`、`SessionInvalid` 和 `Generic`。

默认 `loginError`、`errorMsg`、`errorMessage` 字段原先也被配置为 `InvalidCredentials`，不检查具体含义；`loginError=false/0/no` 同样可能被接受为错误标志。

现在一般错误容器默认保持 `Generic`，可由明确的验证码／账号密码提示细分；否定标志不再作为错误证据。真正的明确账号密码错误仍拒绝，泛化失败同样仍拒绝，不能凭旧票据或单纯 HTTP 200 授予会话。

终端错误代码分别为：

| 代码 | 含义 |
|---|---|
| `credentials_rejected` | 分类器匹配了明确的账号密码拒绝证据；不是对用户输入本身的独立验证 |
| `image_captcha_required` | 图形验证码要求／错误，不是二次验证码，也不是密码错误 |
| `identity_session_invalid` | 明确的登录会话失效 |
| `identity_login_rejected` | 泛化失败，具体原因未确认，不归咎密码 |

请求表单、密码编码、SM2 实现和来源/票据验证未被盲目更改。此次修正不应被宣称为已经证明原真实登录恢复。

## 下一次可取得的脱敏诊断

`identity_failure_evidence` 增加闭合词表中的失败类型、证据来源和标记类别；`identity_submission_profile` 记录既有提交编码以及 credential/checkSingle 分支。不会输出原始文本、账号、密码、Cookie、URL、ticket、CSRF 或验证码。

TUNet 的 `tunet_state_unproven` 是独立问题，不受 Identity 登录是否通过影响。新 `tunet_status_evidence` 记录 JSON/JSONP/旧格式、正负状态、整体状态与请求地址绑定后的状态、证明是否成立。它不输出任何 IP、用户名或返回正文，也不放宽在线/离线判断。

## 验证与交付范围

15 项本轮专项测试通过，其中 7 项先在旧实现中失败；原有 290 条 passed 台账逐项保留，未重跑。一个旧的“布尔通用错误等于账号密码错误”测试按明确的新契约改名并验证，旧结果不被当作新结果。

真实执行路径的本地 fixture 验证了单次 POST、明确失败、不产生认证成功、正确诊断类别及敏感文本不入日志。另验证通用错误不掩盖验证码、显式密码拒绝仍有效、隐藏模板不误报，以及 TUNet 不匹配地址仍保持未证明。

终端验收程序已按新源码实际重建；`--plan --case identity_session` 显示仅统一认证一项。全部 Rust 目标（含 `terminal-check`）类型检查通过。存在原有未使用代码等警告，没有声称零警告。

本轮没有重新运行真实登录，也没有启动 App。修改了共享源码及终端二进制，未替换已安装的 Flutter App framework；终端启动器使用当前源码，不会调用旧二进制。Flutter/桥接/Cargo 依赖未修改。

## 当前验收入口

本文原有的 Shuimuli 终端操作步骤已退役并删除，不应按历史说明发起认证或校园请求。当前 Rust 后端回归与真实只读验收请按 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md) 执行；本报告的结果只描述当时的诊断状态。

源代码备份、补丁、实际报告摘要和本地验证结果保存在 `.local/failed-login-diagnosis-20260918/`。
