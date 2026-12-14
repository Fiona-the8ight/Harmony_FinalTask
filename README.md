# 别吃错（HarmonyOS NEXT）

面向不会用 AI、用药常识薄弱的普通患者的 **「医嘱核对 + 用药提醒」** 助手。核心主张：不让用户凭记忆决定怎么吃药，用户说的只是待核实的线索，必须经过说明书核对、人工确认才会生效。

## 当前进度

- [x] HarmonyOS NEXT Stage 模型工程，API 26.0.1，DevEco Studio 26.0.1.450 可编译
- [x] 暖杏赤陶配色（方案 A）+ 大字号、大按钮的适老化界面
- [x] 今日用药时间轴、打卡、进度、药单、设置页
- [x] 加药向导：口语输入 → 多轮追问 → 说明书比对 → 确认卡 → 入药单
- [x] 记错用法拦截：对比卡 + “医生特别交代”二次确认
- [x] 多种剂型与多频次：片/粒/袋/支/瓶/毫升（量杯）；加药向导常用 1–4 次快捷选择，修改页用数字滚轮选剂量（0.5–20，支持 `.5`）、自由输入单位，并用数字滚轮选每天 1–5 次；多个时间点分别打卡与提醒
- [x] 药单完整 CRUD：搜索药名或拼音首字母（如 `pdl` → 蒲地蓝、`blf` → 布洛芬），编辑剂量/频次/时段/饭前饭后、删除整种药
- [x] 每日时间轴 CRUD：按时间点打卡/撤销、修改用法、删除单个服药时间点或整种药
- [x] 库外药 Agent 兜底：内置库没有的药（如小柴胡颗粒）由 DeepSeek 生成“AI参考·待核对”卡片，须对照药盒确认后才可加入
- [x] 重复成分提醒（感冒灵 + 泰诺，演示数据）
- [x] DeepSeek 在线意图识别（`deepseek-flash`，JSON 输出）+ 本地规则离线兜底
- [x] 系统通知：权限申请、真实系统通知、打卡/清除时取消；代理提醒不可用时自动降级
- [x] 本地持久化（Preferences）与重启恢复
- [x] 自定义品牌图标、色板、签名与上架资料、测试报告、答辩稿
- [ ] 服务卡片 / 跨设备流转（选题论证中的加分设想，本次 MVP 未实现）

## 快速运行

本机 DevEco Studio 位于 `D:\deveco_studio_app\DevEco Studio`，模拟器镜像与实例在 `D:\deveco_studio_app\emulator_data`。

```powershell
# 1. 编译（脚本内已配置 SDK、Node、JBR 与 restool 所需的 DLL 搜索路径）
cmd /d /c "scripts\build-debug.cmd assembleHap --mode module -p product=default -p buildMode=debug --no-daemon"

# 2. 安装到已启动的模拟器（开发阶段 HAP 未签名，模拟器允许 hdc install）
& 'D:\deveco_studio_app\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' install -r `
  'C:\Users\27883\Desktop\Harmony_FinalTask\entry\build\default\outputs\default\entry-default-unsigned.hap'

# 3. 启动
& 'D:\deveco_studio_app\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' shell `
  "aa start -a EntryAbility -b com.example.biecuocuo"
```

也可以用 DevEco Studio 打开工程根目录，点击 Run 启动到模拟器（`BieCuoCuoPhone`，HarmonyOS 7.0.0(26.0.1)，Mate 90 Pro）。

## 在线与离线

- **不填 Key**：默认使用本地规则解析器，同样能完成全部演示路径，不产生网络请求与费用。
- **填 Key**：在「设置 → AI 服务」粘贴 DeepSeek Key，点保存。Key 只写入本机 Preferences，不会进入源码或 git。
- 模型为 `deepseek-flash`，采用 JSON 模式；每次只发送当前一句输入、固定短提示和当前药名，不发送整段聊天历史；`max_tokens: 420`，相同输入命中内存缓存，单次发送只调用一次、不自动重试。
- 真实联调实测（2026-12-14，助手侧共 4 次）：阿托伐他汀 577 tokens、999 感冒灵 486 tokens、小柴胡颗粒（意图识别 688 + AI 参考整理 540）1228 tokens，合计 2291 tokens，按官方当前峰时价格约 1 分钱。详见 [docs/08-联调与费用记录.md](docs/08-联调与费用记录.md)。
- 网络失败、Key 失效或返回异常时，`AgentService` 自动回退本地规则，界面标记为「网络异常 · 本地核对」。

## 安全边界

1. 应用**不诊断、不推荐处方药、不给出具体医疗建议**。
2. 内置药品说明书是**课程演示用简化数据**（9 种药、少量字段，覆盖片/粒/袋/支/瓶/毫升等剂型），不能替代真实说明书和医嘱。
3. LLM 只负责理解用户口语并抽取字段；剂量、频次、重复成分等结论全部由本地确定性规则得出。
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
  service/StorageService.ets    Preferences 持久化与对象恢复
  service/PinyinSearch.ets      药名拼音首字母转换与搜索匹配
  pages/Index.ets               全部界面（今日 / 药单 / 加药向导 / 设置 / 提醒弹层）
design/                         品牌图标源 SVG、PNG、拼合预览
scripts/build-debug.cmd         命令行构建脚本
docs/                           选题论证、需求、技术、测试、发布、答辩与 AI 使用说明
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
