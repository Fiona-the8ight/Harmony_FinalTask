# 药渐康（HarmonyOS NEXT）

面向不会用 AI、用药常识薄弱的普通患者的 **「医嘱核对 + 用药提醒」** 助手。核心主张：不让用户凭记忆决定怎么吃药，用户说的只是待核实的线索，必须经过说明书核对、人工确认才会生效。

## 当前进度

- [x] HarmonyOS NEXT Stage 模型工程，API 26.0.1，DevEco Studio 26.0.1.450 可编译
- [x] 清澈高透明界面：暖杏/雾粉/浅金/薄荷环境光斑；App 与桌面卡片全部控件移除 `backgroundBlurStyle` 磨砂，改用 13%–20% 透明度色材、全圆角与柔和投影；按钮、筛选胶囊、打卡圆钮、输入框、气泡、卡片、底栏和弹窗均无描边，背景色块可直接透出
- [x] 今日用药时间轴、环形完成进度、打卡/撤销、药单、设置页；跨日后自动清零当日打卡，不重复扣药盒余量
- [x] 加药向导：口语输入 → 多轮追问 → 说明书比对 → 确认卡 → 入药单
- [x] 记错用法拦截：对比卡 + “医生特别交代”二次确认
- [x] 多种剂型与多频次：片/粒/袋/支/瓶/毫升（量杯）；加药向导常用 1–4 次快捷选择，修改页用数字滚轮选剂量（0.5–20，支持 `.5`）、自由输入单位，并用数字滚轮选每天 1–5 次；多个时间点分别打卡与提醒
- [x] 药单完整 CRUD：搜索药名或拼音首字母（如 `pdl` → 蒲地蓝、`blf` → 布洛芬），编辑剂量/频次/时段/饭前饭后、删除整种药
- [x] 药盒余量：可为每种药登记余量，打卡自动扣减、撤销自动加回；用完/不足一次/仅够下一次会醒目提示，并可按“待补药”筛选
- [x] 标签与筛选：编辑页可自定义最多 6 个标签，也可直接点选已有标签；药单支持按“用药中 / 待补药 / 已暂停”和自定义标签二级筛选
- [x] 暂停与恢复提醒：停药或疗程结束后可暂停该药，立即取消排程并从今日时间轴隐藏，药单仍保留；恢复后重新计入今日进度并补排每日提醒
- [x] 每日时间轴 CRUD：按时间点打卡/撤销、修改用法、删除单个服药时间点或整种药
- [x] 库外药 Agent 兜底：内置库没有的药（如小柴胡颗粒）由 DeepSeek 生成“AI参考·待核对”卡片，须对照药盒确认后才可加入
- [x] 重复成分提醒（感冒灵 + 泰诺，演示数据）
- [x] DeepSeek 在线意图识别（`deepseek-flash`，JSON 输出）+ 本地规则离线兜底
- [x] 问药/加药口语 Agent：支持“这个999感冒药可不可以吃完面条以后吃啊”这类完整口语；先直接回答进食时机与重复用药风险，再把“吃完面条以后”归一到“饭后”，只追问缺少的剂量/频次/时段，最终生成确认卡。任意阶段都可继续问副作用、注意事项，离线时只回答当前草稿/药单能确认的有限信息
- [x] 系统提醒：优先使用代理提醒（响铃约 20 秒、可延后 10 分钟且最多 3 次）；授权或恢复演示数据后为缺少排程的用药自动补排，代理提醒不可用时降级为真实系统通知/应用内提醒
- [x] 跨进程本地持久化与重启恢复：主状态存入关系型数据库 RDB，由 UIAbility 与 FormExtensionAbility 共享；药单、余量、标签、暂停状态、当日打卡日期与提醒 ID 均可恢复，旧版 Preferences 数据首次升级自动迁移
- [x] 鸿蒙服务卡片（Form Kit）：2×2 桌面卡片展示“下一次该吃的药”，通过 `FormLink` 在 `FormExtensionAbility` 中一键打卡、扣减余量并推进下一条；主应用与卡片双向同步，应用升级后卡片保留
- [x] 软键盘适配：问药输入框保持可编辑，聚焦/点击时通过 `IMEKit.showTextInput(RequestKeyboardReason.TOUCH)` 主动拉起软键盘，回车提交调用 `keepEditableState()`
- [x] 自定义品牌图标、色板、上架资料、测试报告、答辩稿
- [ ] 跨设备流转 / 分布式协同（子女端—老人端—手表—智慧屏，属于后续规划）
- [x] 可安装的调试签名 HAP：由 DevEco 自动签名生成，`hap-sign-tool verify-app` 校验通过；证书、Profile 与私钥只在本机，不进入 git
- [ ] 正式发布证书 / AppGallery 上架包（`.app`）与真机代理提醒响铃时长验证（课程交付为调试签名 HAP）

## 快速运行

本机 DevEco Studio 位于 `D:\deveco_studio_app\DevEco Studio`，模拟器镜像与实例在 `D:\deveco_studio_app\emulator_data`。

```powershell
# 1. 编译（脚本内已配置 SDK、Node、JBR 与 restool 所需的 DLL 搜索路径）
cmd /d /c "scripts\build-debug.cmd assembleHap --mode module -p product=default -p buildMode=debug --no-daemon"

# 2. 安装到已启动的模拟器或已授权调试设备（优先使用 dist 中的最终签名包）
& 'D:\deveco_studio_app\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' install -r `
  'C:\Users\27883\Desktop\Harmony_FinalTask\dist\yaojiankang-1.0.0-debug-signed.hap'

# 3. 启动
& 'D:\deveco_studio_app\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' shell `
  "aa start -a EntryAbility -b com.example.biecuocuo"
```

构建后原始产物位于 `entry/build/default/outputs/default/`。本机存在 DevEco 自动生成的 `.sign/sign-config.json5` 时，Hvigor 自动执行 `SignHap` 并生成 `entry-default-signed.hap`；没有本机签名材料时只能得到未签名调试包。也可以用 DevEco Studio 打开工程根目录，点击 Run 启动到模拟器（`BieCuoCuoPhone`，HarmonyOS 7.0.0(26.0.1)，Mate 90 Pro）。

### 模拟器提示 `9568332 install sign info inconsistent`

这不是源码编译失败，而是模拟器中旧安装包与新构建的签名不一致。本项目早期曾直接装入未签名调试包，后来改用 DevEco 自动调试签名；`hdc install -r` 或 IDE Run 不能用新签名覆盖旧无签名包。只执行 `bm uninstall -k` 也不够，因为保留用户数据时会一起保留旧签名信息，必须先完整卸载再安装 `dist/yaojiankang-1.0.0-debug-signed.hap`。

2026-12-16 已在本机模拟器完成修复：先备份 Preferences，完整卸载旧包，安装签名包，再恢复并验证原药单数据；随后再次安装签名包成功并实际启动到前台。完整证据、数据恢复步骤与后续预防方法见 [docs/10-模拟器安装签名冲突排查.md](docs/10-模拟器安装签名冲突排查.md)。若继续使用 Form 桌面卡片，请在完整卸载后重新从桌面添加一次卡片。

## 在线与离线

- **不填 Key**：默认使用本地规则解析器，同样能完成全部演示路径，不产生网络请求与费用。
- **填 Key**：在「设置 → AI 服务」粘贴 DeepSeek Key，点保存。Key 只写入本机应用数据库，不会进入源码或 git。
- 模型为 `deepseek-flash`，采用 JSON 模式；意图识别只发送当前一句输入、固定短提示与当前药名，自由问答额外发送药单摘要和当前草稿（药名、剂量、频次、时段、提示），不发送整段聊天历史和身份信息；`max_tokens: 420`，相同输入命中内存缓存，每次发送只调用一次、不自动重试。
- 真实联调实测（2026-12-14，助手侧共 4 次）：阿托伐他汀 577 tokens、999 感冒灵 486 tokens、小柴胡颗粒（意图识别 688 + AI 参考整理 540）1228 tokens，合计 2291 tokens，按官方当前峰时价格约 1 分钱。2026-12-15 再测商品名“感康”：意图识别 615 tokens + AI 参考整理 540 tokens，共 1155 tokens；两次自由问答分别 513、475 tokens；口语时机咨询 745 tokens，均覆盖对应药名并保留当前追问。详见 [docs/08-联调与费用记录.md](docs/08-联调与费用记录.md)。
- 网络失败、Key 失效或返回异常时，`AgentService` 自动回退本地规则，界面标记为「请求失败 · 本地兜底」；在线请求返回但未提取到药名时会显示“在线 AI · 已响应”并给出明确重试提示，避免把“请求成功”误写成“医疗结论已核对”。

## 安全边界

1. 应用**不诊断、不推荐处方药、不给出具体医疗建议**。
2. 内置药品说明书是**课程演示用简化数据**（9 种药、少量字段，覆盖片/粒/袋/支/瓶/毫升等剂型），不能替代真实说明书和医嘱。
3. LLM 负责理解口语、整理参考字段和回答通用用药信息；是否加入药单、剂量/频次是否一致、重复成分等结论仍由本地确定性规则和用户确认决定。自由问答不诊断、不调整处方，特殊人群/严重不良反应/信息不足时会提示咨询医生药师或及时就医。
4. 用户说法与说明书不一致时不落库，要求核对；医生特别用法必须二次确认。
5. 内置库没有的药：在线模式由 Agent 生成“AI参考·待核对”卡片并明确提示可能有误，用户必须对照药盒确认后才可保存（保存后标注“AI参考·已对照药盒”）；无 Key/断网时不猜测，提示配置 Key 或咨询医生药师。库外药组合仍转人工提示。详见 [docs/03-技术实现说明.md](docs/03-技术实现说明.md)。

## 工程结构

```text
entry/src/main/ets/
  common/Theme.ets              配色与固定文案
  model/Medication.ets          数据模型与消息模型
  data/DrugGuide.ets            内置演示说明书 + 查找/重复成分工具
  service/LocalParser.ets       离线口语解析
  service/DeepSeekService.ets   DeepSeek JSON 意图解析（小请求、带缓存）
  service/AgentService.ets      Agent 编排：意图 → 本地工具 → 结构化结果
  service/NotificationService.ets 权限、系统通知、代理提醒与降级
  service/FormService.ets       卡片快照、一键打卡、主应用/卡片双向同步
  service/StorageService.ets    跨进程 RDB 持久化、旧 Preferences 迁移与对象恢复
  service/PinyinSearch.ets      药名拼音首字母转换与搜索匹配
  entryformability/EntryFormAbility.ets  FormExtensionAbility 生命周期与 FormLink 事件
  widget/pages/MedicationWidget.ets      2×2“下一次用药”桌面服务卡片
  pages/Index.ets               全部界面（今日 / 药单 / 加药向导 / 设置 / 提醒弹层）
design/                         品牌图标源 SVG、PNG、拼合预览
scripts/build-debug.cmd         命令行构建脚本
docs/                           选题论证、需求、技术、测试、发布、答辩与 AI 使用说明
docs/pdf/                       按页数要求导出的最终 PDF
dist/yaojiankang-1.0.0-debug-signed.hap  最终可安装调试签名包
```

## 交付文档索引

| 交付物 | 文档 |
|---|---|
| 选题论证（≤1 页） | [docs/01-选题论证.md](docs/01-选题论证.md) |
| 需求文档（1–2 页） | [docs/02-需求文档.md](docs/02-需求文档.md) |
| 技术实现说明（1 页） | [docs/03-技术实现说明.md](docs/03-技术实现说明.md) |
| 测试与验证 | [docs/04-测试与验证.md](docs/04-测试与验证.md) + `docs/screenshots/` |
| 发布准备产物 | [docs/05-发布准备.md](docs/05-发布准备.md) |
| 答辩演示稿 | [docs/06-答辩演示.md](docs/06-答辩演示.md) |
| AI 使用范围标注 | [docs/07-AI使用说明.md](docs/07-AI使用说明.md) |
| 真实 LLM 联调与费用 | [docs/08-联调与费用记录.md](docs/08-联调与费用记录.md) |
| 期末验收与提交核对 | [docs/09-期末验收核对.md](docs/09-期末验收核对.md) |
| 模拟器安装签名冲突排查 | [docs/10-模拟器安装签名冲突排查.md](docs/10-模拟器安装签名冲突排查.md) |
| 卡片同步与界面修复（12-16） | [docs/11-卡片同步与界面修复.md](docs/11-卡片同步与界面修复.md) |
| 清澈透明材质改版（12-16） | [docs/12-清澈透明无描边材质改版.md](docs/12-清澈透明无描边材质改版.md) |

## 最终提交

- 可直接查看的定稿 PDF：`docs/pdf/`，包含三份有明确页数约束的交付文档（选题论证 1 页、需求文档 2 页、技术实现说明 1 页）；测试、发布与答辩详稿保留可编辑 Markdown。
- 可安装产物：`dist/yaojiankang-1.0.0-debug-signed.hap`。
- 一键提交压缩包：`dist/药渐康-期末大作业提交包.zip`，包含源码、`.git` 提交历史、文档、截图、设计源文件、最终 HAP 与 PDF；不含 `.sign`、API Key、私钥、证书材料与构建缓存。
- 打包后可用 `Get-FileHash -Algorithm SHA256` 核对，哈希与验收记录见 [docs/09-期末验收核对.md](docs/09-期末验收核对.md)。
