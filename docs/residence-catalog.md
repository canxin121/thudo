# 宿舍楼栋与洗衣设备展示

## 位置目录

`lib/data/residence_catalog.dart` 内置固定的位置 ID 和来源楼栋 ID 对应关系。

2026-10-04 通过 Shuimuli 正在运行的 App 所持有的 `LaundryReadGateway`，串行读取 SDK 的楼栋目录：

- 杰力：`https://api.cleverschool.cn/washapi4/device/tower`。
- 海乐：`https://yshz-user.haier-ioc.com/position/nearPosition`，查询范围、过滤与解析由 TsinghuaKit 的 `washer_read.rs` 负责。
- 小蓝：本次返回 `TsinghuaKitException(laundry:service_unavailable)`，没有据此编造 ID 或设备数据。

首版目录含 59 个位置，其中 58 个宿舍位置、1 个化学系设备位置，以及 94 个不同的 `(provider, buildingId)` 对应关系。化学系只出现在洗衣位置选择中，不作为宿舍选项。

当前内置范围是这次成功取得并确认的全部位置，不代表已取得全校每一栋宿舍的权威总表。小蓝目录及其他未返回的位置需要后续通过真实来源补全。在线目录仍会增补选择项；无法确认属于宿舍的新位置只列在洗衣位置中，不自动冒充宿舍。

同一物理楼栋在不同来源中使用不同 ID，例如紫荆 4 号楼对应杰力 `ldycs8x`、海乐 `43730`。新偏好保存稳定的 `zijing-4`，显示名称不作为请求参数。东／西侧和单元的来源 ID 保留在对应关系中，读取设备后继续显示位置。杰力目录的南区 33 号楼有两个名称共用同一 ID `8wgpu8c`，只请求一次。

内置数据仅用于位置选择。设备状态仍由 Rust SDK 实时读取；每次读取先使用最新来源目录确认对应关系。仅当前楼栋涉及的目录或设备请求失败才计入部分结果；其他楼栋或提供商的目录失败不能冒充本楼设备缺失。全部设备来源失败时返回错误。

## 界面行为

- 宿舍设置只使用区域和楼栋两个选择器，无自由输入楼名和“洗衣机使用同一栋楼”开关；洗衣楼栋始终跟随宿舍。读取旧设置时迁移原先不一致的洗衣选择。
- 旧楼名只通过明确的目录别名迁移；无法匹配的旧名称要求重新选择。
- 旧单品牌楼栋 ID 可以迁移到同一物理楼栋的全部已确认来源。
- 洗衣页面直接列出设备，保留设备类型、位置、状态及剩余时间；不再按品牌分组，也不因旧洗衣房偏好隐藏设备。
- 首页只显示 `OverviewData.courses` 的一份今日课程；独立的下一节课摘要与时间轴不再出现在首页。隐藏课程模块也会隐藏全部课程展示。
- 洗衣入口放在服务目录；登录页只保留校园账号与网络自助登录。
- 首页服务、完整服务目录、课程卡片、服务指标和设备列表共享 `ShuimuliCardGrid`，按实际可用宽度排为 1–4 列，保持相同列宽。

## 定向回归

相关回归位于：

- `test/experience/home_layout_regression_test.dart`
- `test/services/residence_catalog_test.dart`
- `test/services/residence_form_flow_test.dart`
- `test/services/residence_settings_dialog_test.dart`
- `test/services/laundry_selection_test.dart`
- `test/services/laundry_page_test.dart`

这些测试区分 UI 契约、合并与错误保留行为、真实目录读取。离线 fixture 不作为第三方服务在线成功的证据。

### 2026-10-04 本轮结果

- 34 项不同的定向回归通过；窗口缩放时丢失摘要状态的问题在渲染回归中发现，修复后失败项通过。额外确认列数改变不重建已有卡片状态，以及只选区域未选楼栋时不能保存。
- 受影响 Dart 文件及新增回归的静态检查通过。
- 使用 App 自己的 `LaundryReadGateway` 与生产 `readPreferredLaundry` 读取紫荆 4 号楼，返回 `combined`、7 组位置、30 台设备；唯一缺失来源为 `directory:xiaolan`，因此结果保持 partial。验证没有修改用户的默认楼栋，没有重新发起校园登录。
- macOS Debug 构建、桥接 hash 校验和代码签名验证通过。最终构建已冷启动，确认仅一个 App 进程，服务页实际显示等宽多列卡片；当前启动日志没有 Flutter 渲染异常或未处理异常。
- 当前校园会话提示过期；本轮没有重新进行校园账号业务验收。此记录不替代 TsinghuaKit 的 backend check。

### 2026-10-04 目录与误报后续修复

- 对照官方最新 HEAD `24fb405ff09301635ec181c85b2126563ebbe9ec`，THU Info 仍使用小蓝，并调用 `https://wash-ltd-thu.aajax.top/buildings/list`。本地版本记录显示该能力在 2026-09-10 的 `2d248d9f`（PR #957）加入，不能据一次接口故障认定提供商已退役。
- 公开目录接口实测 HTTP 502，JSON 为 `upstream service error`；公开 `/healthz` 的凭据健康摘要为 `ok=false`、`lastStatus=401`。这是代理到上游的会话失效，不是用户的清华账号失效。公开 OpenAPI 只列出楼栋目录、单楼设备和健康检查，没有可替代的全量快照端点。本次没有获得小蓝的真实楼栋目录，也没有虚构对应 ID。
- 从当前 App 的 SDK 读取杰力、海乐目录：杰力 62 行、61 个独立来源 ID；海乐 33 个独立来源 ID。海乐两个搜索点的分页全部核对，其中第一个点 `total=134`、共 3 页，第二个点 `total=44`、1 页；清华范围内仍为 33 个来源 ID。两者合计 94 个来源 ID 全部存在于内置 59 个位置中，缺少数量为 0。这是两家已取得目录的覆盖结论，不代表已取得小蓝或全校权威宿舍总表。
- TsinghuaKit 的海乐目录与设备分类改为按 `total` 完整翻页，检测重复页、页号不符、过量响应和不完整分页。字段格式错误不静默丢行。
- 旧实现把 `directory:xiaolan` 加入任何楼栋的设备缺失列表；现改为仅记录该楼实际绑定来源的失败。目录新返回的宿舍也会进入宿舍选择器，动态楼栋 ID 与对应来源一并保存。
- 位置弹窗移除存储说明和同步开关。对于已有完整内置选项的来源，目录刷新失败不妨碍选择；从未取得、也没有内置记录的来源保留紧凑的缺失提示，不将缺少目录伪装为全量成功。
- 使用更新后 App 自己的 `LaundryReadGateway` 与生产 `readPreferredLaundry` 读取当前所选楼栋，得到 `machines=7`、`missing=[]`，确认无关来源的目录故障不再计入该楼设备缺失。Dart 静态分析、Rust `cargo check` 和 macOS Debug 构建通过；没有运行新增测试套件或重新提交校园登录。
