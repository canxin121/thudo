# Shuimuli Flutter 切换到 TsinghuaKit 的实施计划

> 2026-10-03 更新：Shuimuli 已改为同级 `../TsinghuaKit` 的 path 依赖，校园 App 桥直接编译当前 engine 源文件，与 backend check 同源。独立账号管理已经接入现有校园 Runtime。本文下方的固定版本与未接入账号管理描述属于此前迁移记录；完整 `Client` 页面切换仍未完成。当前构建方式以 [集成说明](tsinghua-kit-extraction.md) 为准。

状态：SDK 概览接口与 App 离线集成已开始，生产切换尚未完成。以 2026-09-26 的工作树为准。此文档是 App 集成的执行清单；SDK 的 [Flutter API 迁移矩阵](https://github.com/canxin121/TsinghuaKit/blob/main/docs/flutter-api-migration-matrix.md)可用作方法索引。仓库里尚未跟踪的 `docs/tsinghua-kit-api-reorganization-20260926.md` 含已废弃的系统安全存储方案，本计划采用当前 SDK 的普通 JSON 文件契约。

> 2026-09-27 进展、App 侧组件清单与剩余缺口见 [`docs/tsinghua-kit-migration-checklist-20260927.md`](tsinghua-kit-migration-checklist-20260927.md)。

## 目标与当前基线

完成后，Shuimuli 生产进程只创建一个 `TsinghuaKitClient`，所有认证、业务读取、HTTP、Cookie、缓存、账号绑定和限流都由其同一个 Rust Runtime 与 `CampusHttpTransport` 管理。Flutter 保留页面、路由、表单、显示转换和高层交互。生产源码不再导入 `package:shuimuli/src/rust/**`，不再创建 `CampusRuntime`，也不使用 App 自己的 FRB 生成绑定。Flutter 依赖锁定 TsinghuaKit 公共仓库一个经验证的精确 commit，而不是依靠本机的 `../TsinghuaKit` 路径。

当前事实：

- `pubspec.yaml` 和锁文件现固定公共仓库 `14f430af5376e02716eb4c36ce1c43531fd88cfa`，包版本 `0.2.0-alpha.1`。`lib/main.dart` 仍初始化旧 `RustLib`，`campusRuntimeProvider` 仍调用 `createDefaultCampusRuntime()`。因此解析与 macOS Debug 构建通过不代表生产请求已切换。
- 本地独立 SDK 仓库改为同级的 `../TsinghuaKit`（不再放在 Shuimuli 根目录内部），只保留 `main` 一条分支：`refactor/public-api-v0.2` 已快进合入 `main` 并删除。`3eb896c` 及之后的 `7d28a58`（`service_hall.dart` 导出 `ServiceHallDirectory`）都在 `main` 上，提交已推送。SDK 的 Rust/Dart Overview 已从同一 Client 暴露，有定向单元、公共消费者、桥接和 Rustdoc 编译证据。
- App 依赖已从 `3eb896c` 依次提升到 `7d28a58`（`service_hall.dart` 导出 `ServiceHallDirectory`）再到 `e5d2b573fcfde12a18ee990a98d8823d71e7ff39`（2026-09-29 教学评估域）与 `5e546ab70ade6dbb205ad0d096f9e86f6fbc2b73`（2026-09-29 发票域、银行到款与研究生收入域）再到 `c6d0592654b7d2007ac8e1df42c24c6159e1ab08`（2026-09-29 按课程号查成绩域）再到 `14f430af5376e02716eb4c36ce1c43531fd88cfa`（2026-09-29 教学评估表单读取与提交），`pubspec.yaml` 与锁文件解析到同一 SHA，均为 SDK `main` 上的已推送提交。`services()` 返回的 `ServiceHallDirectory` 现已从公共 domain entrypoint 导出，`tsinghua_kit_thos_controller.dart` 与 `tsinghua_kit_service_hall_read.dart` 里的临时说明已删除。
- Rustdoc Pages 工作流现在只在 SDK `main` 上触发。`refactor/public-api-v0.2` 上既有的手动工作流运行记录（因 `github-pages` 分支保护未部署）属于历史；后续以 `main` 的部署结果为准，未实际部署前不要称 Pages 已更新。
- SDK 的 Flutter facade 已有双账号 Auth、Service Hall、News、Learn、Registrar/Calendar、Overview、Library、Classrooms、Campus Card、Electricity、SelfService、Portal、Bank（银行到款与研究生收入）与本机网络资料入口；它们都从一个 `TsinghuaKitClient` 取得。App 新增 `tsinghuaKitClientProvider` 和独立首页展示映射，但尚未接入生产路由。现有 App 的通用旧 gateway 仍有 72 个异步入口（含普通/来源感知重复读取）。
- 2026-09-29：SDK 另已发布三个**零新认证的只读教务域**——培养方案完成情况、体测成绩、教学评估问卷列表。它们复用既有 INFO/WebVPN 会话，但仍**没有对应的 App seam 或页面**：本批 App 侧只补了 `lib/data/tsinghua_kit_failure.dart` 的 `program`/`physical_exam`/`assessment` 服务回退与 `assessment:not_available` 专有文案（该码表示服务自己声明“当前未开放”，不是失败，也没有可重试动作）。教学评估的每行只暴露一个不可伪造的 `referenceId`（Dart 侧字符串句柄，不是服务路由，也不带任何行序号），随 Rust 会话失效而失效，App 不得持久化或跨 Client 复用。
- 2026-09-29：SDK 又发布一个**零新认证的只读生活域**——电子发票列表与报销凭证 PDF。它同样复用既有 INFO/WebVPN 会话，App 侧目前**既没有 seam 也没有文案行**。接入时的三条硬约束：金额是精确整数分（Dart 侧 `BigInt`，不得经 `double`）、`referenceId` 只是同一 Client 最近一次 `list` 的有效句柄（不可持久化、不可跨 Client 复用）、凭证字节只在响应真的是 PDF 时返回（不得把任意字节当凭证）。该域的 handoff 是一次性 ticket 两跳交换，结果不明确时报未确认且不重放。
- 2026-09-29：SDK 又发布一个**零新认证的只读生活域**——银行代发到款（含基金会账本）与研究生收入对账单。它同样复用既有 INFO/WebVPN 会话，App 侧目前**既没有 seam 也没有文案行**。接入时的四条硬约束：金额是精确整数分（Dart 侧 `BigInt?`，且 `null` 表示“服务在那一列什么都没印”，**不等于零**；不得经 `double`）、两个账本是同一主机同一映射下的两条路径而不是一次合并读取（`BankLedger.main` / `foundation` 切账本会重新 handoff）、研究生收入的两个日期边界必须是八位 `YYYYMMDD`（非法区间在**发请求之前**被拒，App 不要把自由文本拼进去）、年份清单由服务给出（一次读取按该账号实际有记录的年份批量取，不能凭空指定年份）。该域的两个主机名是从参考实现的主机表**推断**的，不是观察到的响应；线上可用性未验证。
- 2026-09-29：SDK 又发布一个**零新认证的只读教务域**——按课程号查询单门课程成绩。它复用网上服务大厅（thos）已有的映射与一次性 handoff，因此没有新增 selector、主机或映射，App 侧目前**既没有 seam 也没有文案行**。接入时的三条硬约束：`XH`（学号）由 Rust 从已证明的账号内部派生，既不是参数也不是结果字段，App 不得试图传入或自行拼接；查询结果是**每次实时读取**而非缓存，成绩可能被教务修订，App 不得把一次结果当作长期有效的定论；响应里没有课程名/学分/成绩字段时那是服务自己的“无结果”（`empty`）而不是失败，但字段存在却无法解析时必须报错，不得退化成空的成功结果。课程号在**发请求之前**被验证（ASCII 字母数字加 `-`/`_`，长度有界），非法值不会变成服务端查询。
- 2026-09-29：SDK 发布了**第一个非只读的学校服务动作**——教学评估表单读取（`AssessmentClient.form`）与提交（`AssessmentClient.submit`），与前述评估列表共用同一个 selector 与映射，因此同样没有新增 selector、主机或映射。App 侧目前**既没有 seam 也没有页面**，`lib/data/tsinghua_kit_failure.dart` 也尚无对应文案行。若日后接入，四条硬约束必须先落到 seam 上：提交体**不可伪造**——App 交出的只是分数与评语（`AssessmentAnswers`），服务自己的隐藏事务字段由 Rust 从已读取的表单补齐，App 不得构造、缓存或改写整张表单；`AssessmentForm` 是**显示副本**，把它回传并不构成提交，答案必须按 `referenceId` 送回，且人数与题数必须与服务渲染的**逐位置完全一致**（少送会被拒，不会被当成“保持原值”）；提交是**一次性**写操作，`outcome_unconfirmed` 表示“已发出但结果不明”，App 不得自动重试，也不得在 UI 上把它渲染成成功——只有重新读取列表才能定论；调用方送错值（越界分数、形状不符）与结果不明是**两个不同的错误码**（`invalid_input` 与 `outcome_unconfirmed`），前者可以在**同一张表单**上改正后重送，后者不能。
- 2026-09-29：SDK 又发布两个**无校园账号绑定的第三方只读域**——宿舍洗衣机状态（杰力洗衣 / 海乐生活 / 小蓝洗衣三家厂商）与清紫源泉桶装水订水户查询。它们**不复用** INFO/WebVPN 会话，也**不是** INFO 允许名单里的主机：三家洗衣厂商与订水厂商各自运营自己的主机（订水是明文 HTTP 部署），既不识别校园账号也不接受校园凭据，参考实现也让用户自己输入楼栋与订水编号。因此这两个域**不需要登录**，App 不要把它们的入口放在"未登录"门禁后面，也不要显示成账号数据。App 侧目前**既没有 seam 也没有文案行**。接入时的五条硬约束：请求由 Rust 用**独立的 Cookie-free 传输层**发出（复用同一个 transport 类型，因而仍在统一请求门禁与 POST 独占派发内，但不可能把校园 Cookie 带到第三方主机），App 不得自己发请求；读的结果**不缓存、不持久化**——厂商自己的快照时间（`fetchedAt`）原样上报，设备状态按分钟变化，存一份下来立刻就是错的；海乐的 `failedCategories` 非空表示**部分读取**，必须按"读了一半"渲染而不是当完整列表；订水侧只暴露查询，**下单端点根本没有被建模**（模块里不存在该路径常量），App 不要试图拼一个；楼栋名、房间号与住户姓名是账号相关或个人信息，桥接层的 `Debug` 已脱敏，App 不得把原始记录写进日志。三个厂商与订水厂商的**线上可用性均未验证**。
- 2026-09-29：SDK 又发布一个**零新认证的只读域**——体育场馆资源与预约记录（`体育场馆`）。它复用既有 INFO/WebVPN 会话（selector `5539ECF8CD815C7D3F5A8EE0A2D72441`，映射 `a5a70f88…`，主机 `50.tsinghua.edu.cn`），但仍**没有对应的 App seam 或页面**，`lib/data/tsinghua_kit_failure.dart` 也尚无 `sports` 文案行。接入时的六条硬约束：场馆的时段表在**内联脚本**里（`resourceArray.push` / `addCost` / `markResStatus`），解析器只读语句实参、绝不求值，App 不要试图在 Dart 侧重解析 HTML 或脚本；时段携带的 `resHash`、记录行的 `bookId` / `payId` 与已配置手机号都是**令牌或个人信息**，桥接层 `Debug` 已脱敏，App 不得写进日志、不得当作用户可见文案；`cost` / `price` 是服务原样文本，**没有单位证据**，不得折算成金额显示（与银行到款/发票的精确整数分域不同）；一次资源读会发出**三次**有界派发（限额页、时段页、手机号页），全部经统一请求门禁，App 不要为提速而并行重复调用；预约记录是**两张表**（未支付在前、已支付在后），每行带自己的 `method` 文本，App 按它分区展示而不要靠位置猜；场馆域的下单、退订与验证码**已于 2026-09-30 补齐**（见本文档下方的写入半条目）；此前"场馆域根本没有这些常量或方法"的描述**已过时**，**支付**仍然不可达（只有文档常量），**改手机号**在引擎模块里实现、有测试，但**没有**跨过桥接层，因此 App 侧仍然拿不到。该域**线上可用性未验证**。
- 2026-09-29：SDK 在**既有**成绩域上补了一个「旧绩点口径」（`CourseGrade.oldGradePoint`，Rust 侧 `CourseGrade::old_grade_point()`），没有新增 selector、主机、映射或服务，也没有新增请求。接入时的四条硬约束：它是**本地派生口径**而不是服务的第二个值——教务只发一个绩点，这个值是把同一个字母成绩放进旧表里读出来的，App 必须在界面上标明「这是哪套口径」，不得把它与 `gradePoint` 并排放进同一个无标签数字里；表外的成绩（如 `A+`、`P`）沿用**服务自己的** `gradePoint`，App 不得自行推算一个「旧口径」；服务没给绩点时 `oldGradePoint` 也是 `null`，`null` **不是 0**，不得参与求平均或显示成 0；两个字段都来自同一次读取、不会各自过期，但 App 不得把两者相加或混算成一个 GPA。另外参考实现还有一条 `getReport(bx=…)` 的必修/限选筛选**没有实现**：它需要第二个成绩页的响应形状证据，本轮没有观察到，App 不要试图在 Dart 侧自行筛选学科类别。
- 2026-09-29：SDK 在**既有**新闻域上补了四个**一次性写操作**——收藏条目增/删与订阅规则增/删（`NewsClient.addFavorite` / `removeFavorite` / `addSubscription` / `removeSubscription`），没有新增 selector、映射、主机或服务，因此没有任何新的登录路径。App 侧目前**既没有 seam 也没有页面**，`lib/data/tsinghua_kit_failure.dart` 已补三条文案行（`news:outcome_unconfirmed`、`news:context_mismatch`、`news:invalid_input`），读取 seam（`lib/data/tsinghua_kit_news_read.dart`）仍只有读。接入时的五条硬约束：写操作**只接受本 Client 自己的读所发出的引用**——收藏写要当前页的 `NewsArticleReference`（它绑定链接快照代数，列表里同一篇文章换了链接，旧引用立即失效），订阅删除要最近一次订阅读的 `NewsSubscriptionReference`，订阅新增要最近一次目录读的频道/来源引用；App 不得自己拼服务 id，也不得把引用持久化或跨 Client 复用。**结果未确认（`outcome_unconfirmed`）不是失败**：它表示请求已经发出但服务没有确认，第二次发送就是重复——App 必须按「请勿重复提交」渲染并引导重新读列表，绝不能自动重试，也不得渲染成成功。订阅新增的**同一条件**在一个会话内只发一次（服务会把重复条件存成两条规则），且只有**一次新的订阅列表读**才允许同一条规则再次添加——App 不要为了「重试」而重复点同一条件，也不要自己维护去重表；收藏写会改变列表/搜索缓存里的收藏标记，因此 Rust 会把该账号写时刻之前的页面缓存作废，App 不要自己缓存列表并据此显示收藏状态。引用与 `_csrf`、订阅规则 id 都留在 Rust 与桥接层，桥接 `Debug` 已脱敏，App 不得写进日志；四条写路由的**线上可用性未验证**（本轮未对任何真实账号发起写操作，SDK 侧只做本地验收）。
- 2026-09-30：SDK 又发布一个**零新认证的只读域**——馆藏教参检索与书目详情（`教参平台`，`client.reserves()` / `client.reserves.search({bookName, page})` / `client.reserves.detail({referenceId})`）。它走一个**新的**固定 WebVPN 映射（`e2f25299…`，主机 `reserves.lib.tsinghua.edu.cn`，方案 `http`），但仍在既有的 INFO/WebVPN 会话内，因此没有第二套登录。App 侧目前**既没有 seam 也没有文案行**，`lib/data/tsinghua_kit_failure.dart` 尚无 `reserves` 文案行。接入时的六条硬约束：书目行只有一个**不可伪造的句柄**（`ReservesBook.referenceId`），它只对产生它的那一次检索有效，换一次检索或换一个 Client 就解析不了——App 不得持久化、不得跨 Client 复用、也不得试图拼服务端的 `bookId`；带总数为 0 的空结果是**服务自己说的**（页面印了 `共 0 条结果,0 页`），而**缺计数器、缺字段、缺书名或缺标识**一律是读取失败，App 不得把失败渲染成「没有这本书」；`请您登录个人INFO账户查看教参全文` 是**登录失效**（`session_expired`），不是空目录，App 必须按既有的登录引导处理；总数与页数是 `u64` → Dart `BigInt`，不得经 `double`；封面图与章节链接已被 Rust 改写回本模块自己的映射源，App **可以直接展示链接但不要自己去抓取**（全文阅读需要一次本引擎刻意不实现的校园身份登录，因此 SDK 里没有该入口）；检索书名由 Rust 用服务自己的 `%uXXXX` 私有转义编码，App 传原文即可，**不要**自己预先转义。该域**线上可用性未验证**。
- 2026-09-30：SDK 又发布一个**零新认证的只读域**——图书馆研读间（`研读间`，参考库叫 `cab`，`client.libraryRoom()` / `client.libraryRoom.catalog()` / `client.libraryRoom.records({begin, end})`）。它走一个**新的**固定 WebVPN 映射（`f3f643d2…`，主机 `cab.lib.tsinghua.edu.cn`，方案 `https`），但仍在既有的 INFO/WebVPN 会话内，因此没有第二套登录；`Service` 用的是早已存在的 `library_room`。App 侧目前**既没有 seam 也没有文案行**，`lib/data/tsinghua_kit_failure.dart` 尚无 `library_room` 文案行。这个域的接入约束与馆藏教参照 §27 那条**不同**，必须单独理解：**参考实现的 `"cab"` 恢复策略是一次校园身份登录，而且它提交的登录应用 id 是从 `/ic-web/auth/address` 的响应里正则抠出来的**——本引擎既不实现第二套校园登录，也不接受由响应选定身份登录 app id，所以这条策略**只作为文档常量存在、没有登记为漫游 selector**，参考的 `/ic-web/auth/userInfo` 探针（它存在的唯一目的就是判断要不要跑那次登录）**也从未被请求**。这意味着该域**没有**"另开一次登录就能好"的恢复路径：会话过期就是 INFO/WebVPN 会话过期（`session_expired`），App 走既有登录引导即可，**不要**提示用户去登录研读间应用、更不要提示"重新登录研读间账号"。接入时的六条硬约束：目录与本人预约都是**每次实时读、无缓存**——房间可能被撤下或重新开放，留存目录会把一个不可预约的房间显示成可预约；空目录只能来自服务自己带的空数组（信封 `{"code": 0, "data": …}`，`code` 非 0 或缺 `data` 一律是读取失败），App 不得把失败渲染成「当前没有可预约房间」；**非登录页的 HTML 是读取失败而不是登录失效**（只有共享分类器认出的 WebVPN 门户页/超时页才是 `session_expired`），App 不要把任何解析失败都引到登录引导上；预约窗口 `begin`/`end` 是 `YYYY-MM-DD`，都在**发请求之前**由 Rust 校验（反向、非法日期、超过 `LibraryRoomClient.maxWindowDays == 31` 天一律 `invalid_input` 且**零请求**），App 不要自己拼日期区间也不要靠重试试探上界；成员只带**打印姓名**（`LibraryRoomMember.name`），服务同时发的**校园账号名刻意没有投影**，预约行的**取消句柄也刻意没有投影**——这个 Client 里**根本没有**预约、取消、改联系方式的方法或常量，App 不要试图拼端点；`deviceId` / `minReserveMinutes` / `kindId` 是 `u64` → Dart `BigInt`，而 `roomCount` 是 `u32` → 普通 `int`（两者在 Dart 侧类型不同，不要统一成一种）。该域**线上可用性未验证**。
- 2026-09-30：SDK 在**既有**校园卡域上补了五个**一次性写操作**——挂失（`client.campusCard().reportLoss(transactionPassword:)`）、解挂（`cancelLoss`）、交易密码修改（`changeTransactionPassword`）、限额修改（`modifySpendingLimit`）与圈存充值（`topUpFromBank(amountCents:)`）。五条路由全部落在既有的 `card.tsinghua.edu.cn` 与既有 `Service::CampusCard` 上，全部 `POST` + JSON、**没有任何 CSRF 字段**，因此没有新增 selector、映射、主机、服务或认证方式：写半与只读半共用同一份 card SSO 会话。App 侧目前**既没有 seam 也没有页面**，`lib/data/tsinghua_kit_failure.dart` 本批**未添加**任何 `campus_card` 文案行（只读半的既有条目不变）。接入时的七条硬约束：**结果未确认（`outcome_unconfirmed`）不是失败**——它表示请求已发出但服务没有确认，第二次发送就是重放（可能挂失两次、转账两次），App 必须按「请勿重复提交」渲染并引导重新读 `account()` 看卡的实时状态，**绝不能**自动重试、也不能自动重登后重发——这一点是本域与座位预约**读**的刻意差别；**服务自己的拒绝（`authentication_rejected`）与结果未知是两个不同的错误码**，前者表示什么都没变、输入不对，可以在同一处改正后重送；交易密码是卡自己的服务密码，**不是**账号密码、也不是 card SSO 密码（`campusCard.submitPassword` 那一个），Rust 侧零化包装、不进 DTO、不进日志，App 不得缓存或上报；两个限额参数**就以线字段命名**（`maxconsamtCents` / `maxconstolamtCents`），服务自己的客户端在读半与写半把这两个字段配对**相反**，没有第三份证据能判定谁被转置，因此 App 界面上不得自行断定哪个是「日限额」，要么按线字段呈现、要么明确标注口径不确定；卡号**不是参数**，由 Rust 用已证明的会话重读账户取得并再次按会话账号校验（不符即拒且零请求），App 不得传入或拼 `cardid`；三个金额边界（`minTopUpCents` / `maxTopUpCents` 来自服务自己的输入规则，`maxLimitCents` 是本 SDK **自己的**上界）都在**任何请求存在之前**生效，越界即 `invalid_input` 且**零请求**，App 不要自己放宽；**支付码在本层不存在**——卡的另一充值入口返回一次性支付链接、且被一个属于 `app.cs.tsinghua.edu.cn`（本仓库刻意不实现的 App 专属后端）的版本探针挡着，该路由只作**文档常量**记录，App 不要试图拼端点。五条路由的**线上可用性未验证**，且按仓库约定挂失/解挂/改密/改限额/转账**一律不进入只读验收**（本轮未对任何真实账号发起写操作）。
- 2026-09-30：SDK 在**既有**宿舍电费域上补了一个**一次性写操作**——宿舍电费密码重置（`client.electricity().resetHomePassword(newPassword:)`）。它**没有**新增 selector、映射、主机、服务或认证方式：这条路由与电费读取页是同一个遗留应用的同一张映射根（参考库自己的 `CHANGE_HOME_PASSWORD_URL` 与电费 URL 只差最后一段路径，前缀的映射 token 与引擎 `configured_electricity_flow()` 解析出的那个**完全相同**），因此它复用**读半已经证明过的那条电费会话**，不新建 Cookie jar、不新建 Runtime。参考实现给这条路由登记的是 `"id"` 恢复策略——那是一次**校园身份登录**（会把账号口令 POST 到 `id.tsinghua.edu.cn`），本引擎刻意不实现，策略里的应用 id 只作文档常量、**没有**登记为漫游 selector。App 侧目前**既没有 seam 也没有页面**，`lib/data/tsinghua_kit_failure.dart` 尚无 `dorm` 文案行。接入时的七条硬约束：写操作**恰好发一次**、结果未确认（`outcome_unconfirmed`）**绝不重发**，因为一次可能已经生效的改密再发一次就是重放，App 只能提示「请勿重复提交」并让用户自己去用电页面确认能否登录；**没有**「被拒绝」这个结果——这条路由的响应从未被任何客户端观测过（参考实现丢弃返回值），因此没有可识别的拒绝文案，一个带失败标记的回答也只能是「未确认」而不是「没改成」，App **不得**把 `outcome_unconfirmed` 渲染成失败或让用户重试；会话未建立时**在发请求之前**就报 `session_required`（不是 `outcome_unconfirmed`），提示语必须是「先打开宿舍电费页面」而不是「请重试」；**新旧口令都不进 App**：方法只有一个入参，新口令不进 DTO、不进日志、不进错误、也不返回，App 不要在本地留存或回显它，也不要把旧口令传进来（服务自己的客户端送的是**空旧口令**，本 SDK 结构上不接受旧口令参数）；长度上界 `ElectricityClient.maxHomePasswordChars == 64` 是**SDK 自己的**本地边界（服务端规则未被观测），空串、纯空白、含控制字符的值在任何请求存在之前就被拒为 `invalid_input`，App 只需做长度与「两次输入一致」的表层校验，**不要**先行 trim（trim 会把一个不同的口令悄悄变成一个正确的口令）；表单状态属于服务——提交体是这一会话真正取回的那张页面的隐藏字段原样回显，App 不需要、也**不能**自己构造请求体；该域**线上可用性未验证**，且按仓库约定密码重置**一律不进入只读验收**。
- App 的 `lib/app.dart`、登录页、认证 controller 及两项测试已有未提交修改；这些是并行存在的工作，不在本规划中重置或自动纳入提交。其中登录页“密码加密保存在 App 私有目录”的说明与最新 SDK 普通 JSON 行为不符，切换前必须更正。
- 2026-09-30：SDK 在**既有**体育场馆域上补了三个**一次性写操作**与一个验证码读取——下单（`client.sports().makeOrder(slot, captcha)`）、退订（`cancelReservation(reservation)`）与订单表单自己的图片验证码（`captcha()`）。它们**没有**新增 selector、映射、主机、服务或认证方式：三条路由都落在既有的 `50.tsinghua.edu.cn`、既有映射 `a5a70f88…` 与既有 `Service::Info` 上，写半与只读半共用同一份 INFO/WebVPN 会话。App 侧目前**既没有 seam 也没有页面**，`lib/data/tsinghua_kit_failure.dart` 尚无 `sports` 文案行。接入时的八条硬约束：**下单与退订只能由本 Client 最近的读发出的句柄发起**——`SportsResource.bookable` 只对产生它的一次 `resources()` 读有效，`SportsReservationRecord.withdrawable` 只对产生它的一次 `records()` 读有效，换一次读、换一个 Client 或换一个账号都解析不了；App 不得持久化句柄、不得跨 Client 复用、也不得试图拼场馆自己的 `resHash` / `bookId`（句柄背后的场馆号、项目号、日期与费用都由 Rust 从同一次读补齐，调用方传任何标识都不会被接受）；**结果未确认（`outcome_unconfirmed`）不是失败**——它表示请求已发出但场馆没有确认，第二次发送就是重放（可能已经订上一场），App 必须按「请勿重复提交」渲染并引导重新读 `records()` 看账号现在持有什么，**绝不能**自动重试；**场馆自己的拒绝（`authentication_rejected`）与结果未知是两个不同的错误码**——只有场馆**印了自己措辞的**拒绝才判为拒绝（那是「什么都没订上」的定论），读不出措辞的回答一律是未确认，App 不要把两者合并成一个「失败」；**退订没有「被拒绝」这个结果**——这条路由的拒绝措辞从未被任何客户端观测过，因此一个可读但不肯定的回答只能是未确认，App 不得渲染成「没退成」；验证码是**人自己看图的转写**，由 `captcha()` 取到的图片读出后填进 `makeOrder`，Rust **不**代填、不猜测、不重取、不重试，App 每次下单尝试都必须让用户重新看一张图（图片验证码是一次性的），且 `captcha()` 本身是普通读、可以重复请求；**联系电话不是 App 的参数**——下单体里的号码是场馆自己为该账号登记的号码（由 Rust 从上一次读里取回），App 既不能传号码也不能让场馆去联系第三方，若账号尚未登记号码，`makeOrder` 会在**发请求之前**以明确错误拒绝；**支付在本层不可达**——资金结算（`zjjsfw` 映射 `f6f60c93…`、主机 `fa-online.tsinghua.edu.cn`、`/pay/payAction.do`、`/zjjsfw/zjjs/check.do`、`/zjjsfw/zjjs/webPay.do`）只作为**文档常量**记录，**没有**登记为漫游 selector，本 SDK 里也**不存在**支付方法，因此下单**不等于**付款，App 不得提示用户「已支付」，也不得试图拼支付端点；金额只有一个本地上界 `SPORTS_MAX_SINGLE_PAYMENT_COST == 42`（来自观察到的客户端自己的常量，**不是**场馆的限额证据），`cost` / `price` 仍是服务原样文本、**没有单位证据**，不得折算成金额显示。三条路由的**线上可用性未验证**，且按仓库约定预约下单与退订**一律不进入只读验收**（本轮未对任何真实账号发起写操作）。

## 必须先解决的契约差距

| 事项 | 代码现状 | 切换前决定与交付 |
| --- | --- | --- |
| 一次登录与恢复 | 旧 App 依赖 `status`、`hydrateLocalSession`、`reconcileSession`、重试时间与缓存工作台；SDK 有两个 `AccountStatus`、Identity 的 `restoredUnverified` 和显式 `revalidateRestoredSession()`，没有旧 gateway 的恢复调度 DTO | 在 SDK 中给出恢复状态及可重试时间的类型化契约，或明确采用“仅显式重新验证、需要时重新登录”的新版体验。不能在 Dart 根据异常字符串安排自动重登。旧账号缓存 shell 的 `expired + username` 显示与 account-bound 读取应单独验证。 |
| 概览 | SDK 已新增 `client.overview().day(date, ReadPolicy)` 与 Flutter `client.overview.day(date, policy: …)`；App 旧 Controller 仍接旧网关 | App 展示适配器已完成并有定向测试；最终切换时将 provider 注入同一个 Client。Rust 负责缓存来源、部分分区和账号绑定，THOS“待我处理”仍独立于 Learn 作业计数。 |
| 缓存优先启动 | Service Hall 和 News 可选 `cacheOnly/refresh`；Registrar、Learn 等当前 Dart 方法不接受读取策略。旧 App 先 `peekOverview`，随后刷新 | 为概览及需要首帧离线展示的业务提供明确的 cache-only 与 refresh 入口或等价的 Rust 契约；未命中返回错误/缺失，不发网络请求，也不把旧缓存说成实时。所有结果保留 `ReadMetadata` 来源、新鲜度、观测时间与覆盖范围。 |
| 通用服务目录 | 旧 UI 依赖 Rust `serviceCatalog()` 的动态服务证明，并提供“建立服务会话”动作；SDK 只提供分领域的安全操作，没有同义目录 | 将通用导航、图标、排序和可见性变成 Shuimuli 展示配置；实际可用性以具体 SDK 读取/结构化错误为准，不把 Identity 已登录推断成每项服务已证明。删除“先建立会话”操作，业务读取在 Rust 内按需 handoff。网上服务大厅的 `serviceHall.services()` 是另一份校方业务目录，仍正常展示其真实数据。 |
| 字段与引用 | 旧页面按 article/course/task 原始 ID、楼栋下标、设备下标、区域数字 ID 打开后续读取；新 SDK 用当前 Client 的短期不透明引用 | 页面模型同时持有展示文本与 SDK 引用；列表刷新、认证变化后作废旧选择并重取列表。Service Hall 的旧 `unread` 对应 SDK `copies`（Rust 运行键仍为 `unread`）。逐页核对字段差异：如电费历史页面使用六个 `sourceColumns`，当前 SDK 仅暴露时间/金额/状态，需补公开字段或审定新版页面展示；不能悄悄丢信息。 |
| 本机校园网 | SDK `observePortalStatus()` 只证明查询时 TUNet 门户对本机 IPv4 的登记，`connectPortal`/`disconnectPortal` 是显式门户操作；`systemWifiEap` 仅有可保存/填写的本机资料，没有 OS Wi-Fi 连接器或状态证明 | App 将 Identity、SelfService 两个账号与 Portal/EAP 资料分区。Tsinghua Secure 的当前连接状态必须另由受支持的系统适配器证明；无适配器时显示“未能判断”，提供系统 Wi-Fi 设置入口，不能由门户结果推断已登录/未登录。Portal 资料不得送往 EAP，EAP 密码不得送往门户。 |
| 文件与调试验收 | SDK 默认内存存储；可分别配置业务缓存、Identity Cookie 快照、两 Auth 域的凭据、网络资料普通 JSON。Debug live-validation 当前仍硬编码 Shuimuli macOS 容器路径 | App 选择私有绝对目录与稳定 namespace；每一类持久化分别显式开启，登录的 `rememberCredentials` 默认关闭。SDK 的 Debug 验收路径应改为宿主可配置，且继续在正在运行的 App 的同一 Client/Runtime 中执行；只落盘脱敏结果。 |

### 账号与文件约定

- Identity 与 SelfService 是两个可使用不同用户名、密码的 Auth 域。TUNet Portal 和 Tsinghua Secure 是本机网络资料，既不占第三个 Auth slot，也不因 App 启动自动登录。校园卡目标密码属于一次性服务交互。
- 推荐由 App 使用平台应用支持目录，分别传入 `ClientCachePersistence.directory`、`AuthCredentialPersistence.jsonDirectory`、`IdentitySessionPersistence.jsonDirectory` 和 `NetworkProfilePersistence.jsonDirectory` 的独立子目录。以应用标识作为稳定 namespace，不用学号或用户名做 namespace。实际配置只启用用户明确选择持久化的种类；仅创建 Client 不应触发账号登录。
- 选择普通 JSON 意味着保存的密码和 Cookie 可被同一系统用户读取；UI 文案须如实说明。Auth 密码只在对应域一次成功登录且该次显式勾选后保存；SelfService 下次仍须人工完成图片验证码。Identity 快照恢复后只是 `restoredUnverified`，必须由 Rust 明确重新验证。保存/删除网络资料不改变 OS Wi-Fi 或门户在线状态。
- 旧 App 的缓存、账号恢复元数据和加密凭据格式不得假装兼容新版 JSON。切换前先列清旧版已知应用私有路径与格式，离线备份且保留原文件；只迁移经过账号绑定检查的非敏感偏好/可验证缓存。不能可靠迁移的密码或 Cookie 不导入新存储，也不读取到 Dart；首次使用明确提示重新登录并重新选择是否保存。失败迁移有可见状态与恢复办法，不能删除旧文件后显示空白成功页。
- 首页排序、折叠、常用服务等 `DashboardPreferences` 属于 App 展示偏好，可由 Shuimuli 自己的账号作用域 JSON 管理。旧 Rust 偏好的导入必须是一次性、离线且经账号匹配验证；业务结果缓存仍留在 Rust SDK。

### App 改动落点

| 模块 | 当前主要文件 | 迁移后的职责 |
| --- | --- | --- |
| 启动与 Client 生命周期 | `lib/main.dart`、`lib/state/campus_auth_controller.dart` | 只初始化 SDK 桥一次，由 app-scope provider 持有唯一 Client；重建/注销时使页面引用失效，不在页面里创建 Client。 |
| 登录及独立验证码 | `lib/features/auth/login_page.dart`、`second_factor_page.dart`、`usereg_login_page.dart`、`lib/state/campus_auth_controller.dart` | Identity 学段和二次认证走 `client.auth.identity`；网络自助的不同账号、图片及阶段走 `client.auth.selfService`。不把 Identity 学号默认当成已验证的 SelfService 账号。 |
| 首页与偏好 | `lib/data/overview_repository.dart`、`lib/state/overview_controller.dart`、`lib/state/experience_controller.dart`、`lib/features/overview/` | 消费 Rust 聚合与来源；Flutter 仅做颜色、时间标签、排列及账号作用域展示偏好。 |
| 待我处理与流程 | `lib/state/thos_controller.dart`、`lib/features/thos/` | `client.serviceHall` 的待办、完整目录、四种列表和阶段引用；待办卡片的 widget key 可由展示行生成，但不能拿它拼后端 selector。 |
| 其他业务页 | `lib/app.dart`、`lib/features/learn_*`、`lib/features/schedule/`、`lib/features/school_calendar/`、`lib/features/services/` | 逐页替换旧 DTO、自由 ID、下标和异常字符串匹配；统一显示 `ReadMetadata`，业务错误保持可见。`lib/app.dart` 目前还含大量服务动作路由，需要拆小以便逐域检查。 |
| 最终清理 | `lib/data/campus_runtime.dart`、`lib/data/runtime_lifecycle.dart`、`lib/data/service_catalog_repository.dart`、`lib/src/rust/` | 移除旧桥与重复业务规则；保留纯 UI 类型和必要的显示映射。静态门禁覆盖包导入、相对 `src/rust` 路径及旧 `CampusRuntime` 构造。 |

## 实施顺序与每步门槛

### 0. 固定 SDK 候选版本和真实调用清单

把旧 `CampusRuntimeGateway` 及 companion interfaces 的 72 个入口逐项标记为“SDK 对应 / 纯 App 展示 / 合并重复 / 待补 SDK”，记录调用页面、Auth 域、缓存策略、后续引用来源、错误处理。对比页面真正读取的字段，而不只对照方法名。将上表缺口落实为 SDK issue/提交；在 `0.2.0-alpha` 期间定好接口，补 Rustdoc/Dart API 示例和一份只用公开 `package:tsinghua_kit` 导入的消费者编译检查。

完成条件：每个旧生产调用都有去向；概览、缓存策略、服务目录、恢复与电费字段的取舍已写进测试契约。确认 SDK 候选 commit 可从公共仓库取得，再用精确 Git SHA 更新 App 的 `pubspec.yaml` 和锁文件。开发时可在隔离消费者工程用本地 `path: ../TsinghuaKit`，最终 App 不留下路径依赖。SDK `main` 和 Rustdoc Pages 更新到实际发布的 API 后再称其为当前在线文档。

### 1. 补 SDK 中阻碍产品等价的接口

先完成概览与 cache-only 首帧契约，再解决恢复状态/结构化错误、页面所需字段和宿主 Debug 验收路径。新增能力必须进入同一个 Rust `Client` / `ClientHandle`，不另造请求 transport。SDK 自己验证日期、账号、学段、引用有效期和来源；泛化错误仍保留 `service/code/retryAfterMs/diagnosticId`，不暴露 URL、响应正文或凭据。原有 `ReadResult<T>` 的 source、freshness、coverage 在 Flutter facade 中完整保留。

完成条件：Rust 公共 crate 的相关文档示例与定向 fixture 测试通过；Flutter facade 的公开消费者测试覆盖新方法、无效引用、无会话门禁和异常分类；`flutter_rust_bridge_codegen` 只在 SDK 仓库生成桥接文件。SDK 版本/commit 冻结后再投入 App 的全面改造。

### 2. 建立 App 的单 Client 组合根，离线迁移认证交互

新增 app-scope、非 `autoDispose` 的 `tsinghuaKitClientProvider`，`TsinghuaKit.initialize()` 一次，`TsinghuaKit.createClient(...)` 一次，宿主生命周期结束时 `dispose()` 一次。页面和 repositories 只接收这个 Client 的域 facade；登录、二次认证、SelfService 验证码、校园卡目标密码保持一次性交互且串行。旧 `CampusAuthState` 仅保留为 UI 模型，分别投影 Identity 和 SelfService 状态；未知二次认证方式禁止提交。恢复状态、前后台切换和取消排队读取的行为用同一 Client 验证。

迁移期的新页面/仓库可在未接入生产路由的条件下用 fake facade 或无账号本地消费者检查；旧生产 provider 在最后切换前仍独占真实请求。**不创建一份旧 Runtime 加一份新 Client 来做影子请求、对照登录或后台双写。**

完成条件：登录、验证码、恢复、注销的定向 Flutter 测试通过；不同 Identity/SelfService 账号不会互相覆盖；无保存选择时没有新凭据文件；需要保存时只由 Rust 写入约定目录。

### 3. 按依赖链迁移业务页面

1. **网上服务大厅与概览**：先迁“待我处理”及首页计数，再迁四种任务视图和阶段详情；阶段详情保留 `ServiceHallPhaseReference`，列表更新后重新选择。概览仅消费 SDK 的 Rust 聚合结果；各分区错误、缓存新鲜度、Learn 作业与 THOS 待办区别都保留。
2. **Registrar、Calendar、News**：课表/成绩/考试使用 `ReadResult`；新闻先目录和筛选，再文章页与详情，详情使用当前 `NewsArticleReference`，不再传原始 `articleId`。
3. **Learn**：课程目录先于公告/作业/资料/讨论；作业和文件详情使用对应短期引用。文件保存先由用户选路径，交给 SDK `saveFile`，Flutter 不自行访问学校 URL。
4. **Library、Classrooms、Campus Card、Electricity**：按“目录→引用→明细”迁移。校园卡二次交互继续由 Rust 的 `pendingInteraction/submitPassword` 驱动；余额/流水与电费数值保持明确的来源和更新时间，部分覆盖不可显示为完整空结果。图书馆的座位预约、预约记录、取消与插座开关同样按“先读再写”迁移：座位只能取自本 Client 最近一次座位读、取消只能取自最近一次预约记录读，都是不可伪造引用；插座开关用的也是这两个引用（分区来自座位读、座位来自同一路读），不引入任何新引用类型。三者都是一次性写，结果未确认必须按“请勿重复提交”渲染并引导重新读取（预约记录或插座状态），不得自动重试、也不得据此更新本地预约状态；插座开关刻意**不**消费座位引用，所以插座读在写之后仍然可用。
5. **SelfService 与本机网络**：网络自助图片验证码、账号/用量/设备及显式设备断开使用独立 Auth slot；设备断开只消费当前 `SelfServiceDeviceReference`。Portal 状态/连接与 EAP 系统状态拆开显示，网络资料只负责保存和明确自动填写。

每完成一组，定向测试该组的 DTO 映射、错误/空结果、缓存标签、引用失效和取消场景。`ServiceCatalogRepository` 的旧证明矩阵与“建立会话”路由随新服务导航改造一并删除；不以静态卡片代替业务可用性证明。

### 4. 一次性切换生产入口并清理旧桥

当所有页面和 controller 都可从同一个 Client 工作，才将 `main.dart` 的旧 `RustLib.init`、`campusRuntimeProvider` 与生产路由一起切换。此时确保没有 App 自有 `CampusRuntime` 初始化、没有回退到旧 gateway 的隐藏路径，再删除 `FrbCampusRuntimeGateway`、`lib/src/rust`、旧 gateway DTO/验证器和不再使用的生命周期调度器。测试 fake 可以留下狭窄的 UI/repository 接口，但不能重新暴露万能旧网关。检查 Cargokit/CocoaPods 产物中只由 TsinghuaKit 插件提供目标 Rust FFI。

完成条件：`rg` 静态门禁拒绝 `lib/` 的 `package:shuimuli/src/rust` 生产导入；App 锁文件和插件解析到同一指定 SDK SHA；`flutter analyze`、迁移相关 Flutter 定向测试、SDK Rust 定向测试及 macOS Debug 构建通过，启动后能在一个 Client 下完成无账号状态/存储路径检查。Android/iOS/Linux/Windows 至少做插件依赖解析和适用平台的构建检查，未实际构建的平台不得宣称已验证。

### 5. App 集成验收与发布

Shuimuli 只验证 Flutter/App 自身行为，例如同一 `TsinghuaKitClient` 下的页面状态、导航、引用生命周期和存储路径；不再运行 Shuimuli 所有的后端回归或真实账号检查入口，也不把 App 页面请求当作独立后端验收证据。Rust 后端 fixtures、回归、真实只读验收及脱敏报告统一由 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md) 管理。不得通过 Shuimuli 启动重复 Runtime 或绕过统一 transport；App 集成行为检查应使用同一个生产 Client/Runtime。

后端服务是否可用、失败分类和对应 Rust 修复均按 TsinghuaKit 的当前源码及验收记录判断；历史 `v0.1.1` 报告保留为历史证据，不随 App 版本更新而自动变成当前结果。Shuimuli 仍核对首次升级、恢复/过期、无网、不同账号、退出与重新登录、Portal/EAP 独立状态，以及旧文件保留/提示行为，然后发布可回退的 App 构建。回退是安装上一版构建，不是在同一进程同时运行两个 Rust 后端。

## 完成定义

1. App 依赖公共 TsinghuaKit 的经验证精确 SHA，生产只有一个 `TsinghuaKitClient`，没有旧 FRB/Runtime 请求路径。
2. 所有现有可见功能都有 SDK 公共 API 或明确的 App 展示替代；THOS 待办、概览分区、验证码、新闻/作业/阶段详情、校园卡交互和门户/EAP 状态没有信息或语义丢失。
3. Identity、SelfService、网络资料三类数据互不混同；普通 JSON 只在对应显式选择后保存，旧数据保留且用户能看见迁移结果。
4. 定向本地测试、目标平台构建和新版本同 Runtime 的只读线上验收分别记录，不用旧通过记录冒充当前验收。
