<!-- ppt-master-schema: design-spec/v1 -->
# 2026 年度科研工作总结 - Design Spec

## I. Project Information

| Item | Value |
| --- | --- |
| Project Name | annual_review_2026 |
| Canvas Format | ppt169 (1280×720) |
| Page Count | 3 |
| Primary Language | zh-Hans-CN |
| Target Audience | 科室及医院领导、同事（年终总结会） |
| Communication Intent | 汇报并记录本年度科研工作成果 |
| Desired Audience Outcome | 观众快速了解课题、GCP、院内研究、学术获奖四方面的工作及各项目所处阶段 |
| Core Message / Ask / Action | 2026 年科研工作全面推进：省级课题立项、2 项 GCP 任 Sub-I、4 项院内研究、论文比赛一等奖 |
| Delivery Context | 本人现场讲解，每页约 1 分钟；会后可独立阅读 |
| Artifact Afterlife | 存档，作为年度考核材料 |
| Reading Mode | balanced |
| Content Strategy | 严格基于提供内容，不补充不扩写；项目名称保留全称，排版上分出主次 |
| Design Style | ① 稳重蓝金：网格对齐、金色细线分区、关键数字放大 |
| AI Image Acquisition Path | not applicable |
| Generation Mode | continuous |
| Spec Refinement | disabled |
| Speaker Notes | enabled — final Stage-2 proactive policy |
| Custom Animations | disabled — final Stage-2 proactive policy |
| Narration Audio | disabled — final Stage-2 proactive policy |
| Created Date | 2026-11-28 |

## II. Canvas Specification

| Property | Value |
| --- | --- |
| Format | PPT 16:9 |
| Dimensions | 1280 × 720 |
| viewBox | `0 0 1280 720` |
| Margins | left/right 56, top 40, bottom 36 |
| Content Area | x 56–1224, y 40–684 |

## III. Visual Theme

### Theme Style

- **Mode**: custom
- **Mode References**: briefing
- **Mode Behavior**: 主题式标题加一句判断性副标题；每页按成果类别平铺，权重均衡，以"项目—角色—阶段"三要素扫描式呈现，不做论证。
- **Visual style**: custom
- **Visual Style References**: swiss-minimal
- **Visual Style Behavior**: 严格网格对齐和干净留白；深蓝作为结构色（标题条、标签、数字），金色细线与小标记作为分区与强调；直角为主、小圆角标签；关键数字放大；无装饰纹理。
- **Theme**: 院务汇报·稳重蓝金
- **Tone**: 正式、可信、紧凑

### Color Scheme

| Role | HEX | Purpose |
| --- | --- | --- |
| Background | #FFFFFF | 页面底色 |
| Secondary background | #F3F5F9 | 卡片/区块底色 |
| Primary | #1A3A6B | 标题、标签、数字 |
| Accent | #C9962B | 金色分隔线、强调标记 |
| Secondary accent | #4A7BB5 | 次级标签、进度轴已完成段 |
| Body text | #1D2430 | 正文 |
| Secondary text | #5B6578 | 注释、阶段说明 |
| Divider | #D9DEE7 | 细线、边框、未完成进度段 |

## IV. Typography System

### Font Plan

| Role | Character (Reference) | Primary | English if non-English | Fallback tail |
| --- | --- | --- | --- | --- |
| Title | 稳重无衬线粗体 | Microsoft YaHei | Arial | sans-serif |
| Body | 中性无衬线 | Microsoft YaHei | Arial | sans-serif |

- **Title stack**: "Microsoft YaHei", Arial, sans-serif
- **Body stack**: "Microsoft YaHei", Arial, sans-serif

### Font Size Hierarchy

| Purpose | Anchor Size (px) |
| --- | ---: |
| Body | 22 |
| Title | 36 |
| Subtitle | 26 |
| Lead | 24 |
| Annotation | 17 |
| Footnote | 13 |
| Display | 52 |

## V. Layout Principles

### Deck-wide Direction

- **Hierarchy direction**: 左上标题 → 关键数字/分区标签 → 项目条目 → 阶段标记
- **Composition tendency**: 顶部标题带金色短线；正文按分区网格平铺，信息紧凑
- **Cross-page continuity**: 每页同一标题样式、金色短线、页脚"2026 年度科研工作总结 · 页码"
- **Spacing posture**: dense
- **Spacing anchors**: page margin 56, block gap 20, column gutter 24, corner radius 6, body leading 1.45

## VI. Icon Usage Specification

- **Primary bundled library**: tabler-outline
- **Stroke Width**: 2

| Icon Path | Suitable Scenarios |
| --- | --- |
| icons/tabler-outline/certificate.svg | 课题立项 |
| icons/tabler-outline/award.svg | 奖项 |
| icons/tabler-outline/trophy.svg | 奖项 |
| icons/tabler-outline/flask.svg | 临床试验 |
| icons/tabler-outline/microscope.svg | 研究 |
| icons/tabler-outline/building-hospital.svg | 院内项目 |
| icons/tabler-outline/robot.svg | AI 项目 |
| icons/tabler-outline/users.svg | 参与/协作 |
| icons/tabler-outline/clipboard-check.svg | 审查/启动 |
| icons/tabler-outline/lungs.svg | 间质性肺病 |
| icons/tabler-outline/file-certificate.svg | 证书 |
| icons/tabler-outline/database.svg | 数据集 |

## VIII. Image Resource List

| Filename | Dimensions | Ratio | Purpose | Type | Image pattern | Crop Policy | Acquire Via | Status | Reference | text_policy | page_role |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| award_certificate_upright.jpg | 1305×925 | 1.41 | 论文比赛一等奖证书实证 | Photo | 左侧完整显示，细边框加轻微阴影，右侧文字说明 | no-crop | user | Existing | 用户提供奖状照片（已转正并裁去背景） | none | local |

## IX. Content Outline

### Part 1: 年度成果

#### Slide 01 - 年度概览·课题与GCP

- **Audience move**: 不了解全年工作 → 一眼看到四类成果数量，并了解省级课题与两项 GCP
- **Relationships**: 四类成果 membership 于年度工作；GCP 两项 contrast（I期 vs II期），均已启动
- **Composition**: 顶部 4 个 KPI 数字带；下方左侧省级课题卡，右侧两项 GCP 卡（含期别标签、已启动状态）
- **Title**: 2026 年度科研工作概览
- **Core message**: 课题、临床试验、院内研究、学术获奖四线并进
- **Content**: KPI：1 项省级课题 · 2 项 GCP（Sub-I）· 4 项院内研究 · 1 项一等奖 / 课题立项：2027年度市卫生健康委中医药科研项目（省级）/ GCP①：K5501细胞注射液（KN5501）治疗中重度难治性SLE 的安全性、耐受性和初步有效性 I期临床试验 —— Sub-I，已启动 / GCP②：重组人源化单抗 MIL62 注射液治疗 SLE 的有效性和安全性 多中心、随机、双盲、安慰剂对照 II期临床研究 —— Sub-I，已启动

#### Slide 02 - 院内研究进展

- **Audience move**: 知道有院内研究 → 清楚 4 项研究各自的角色与当前阶段
- **Relationships**: 4 项研究 membership 分组（负责 3 项 / 参与方案设计 1 项）；每项 order 于阶段进程（方案设计 → 审查 → 启动 → 入组/数据分析）
- **Composition**: 4 行项目条，每行：图标+项目名（全称）+角色标签+阶段进度轴与当前状态
- **Title**: 院内研究：牵头 3 项，参与 1 项
- **Core message**: 院内研究覆盖痛风、CTD-ILD、AI 智能体与 ASS-ILD，均在稳步推进
- **Content**: 痛风AI慢病管理研究（基于人工智能高质量数据集的痛风慢病管理与治疗预后研究）—负责—科学性审查阶段 / 替尔泊肽 CTD-ILD RCT（替尔泊肽联合标准疗法治疗合并肥胖/超重或2型糖尿病的CTD-ILD的探索性随机对照临床试验）—负责—已启动，完善EDC与流程初跑，等待患者入组 / RAGENT（用于风湿免疫疾病自主证据合成与决策管理的统一多模态智能体架构研究）—负责—伦理审查通过，获取初步数据，分析进行中 / MMF vs CYC 治疗ASS-ILD（多中心、开放标签、随机、平行对照非劣效性临床试验）—参与方案设计—方案完善阶段

#### Slide 03 - 学术荣誉

- **Audience move**: 只知研究工作 → 看到学术成果获得同行认可
- **Relationships**: 证书 link 比赛信息
- **Composition**: 左侧证书照片完整展示；右侧奖项等级大字、比赛名称、会议、颁发单位与日期
- **Title**: 学术荣誉：优秀论文比赛一等奖
- **Core message**: 论文获市级专科分会青年医师论文比赛一等奖
- **Content**: 一等奖 / 2026年风湿免疫疾病青年医师优秀论文比赛 / 重庆市医师协会风湿免疫科医师分会 2026年学术年会 / 颁发：重庆市医师协会 · 2026年8月21日
- **Images**: award_certificate_upright.jpg

## X. Speaker Notes Requirements

- **Generation**: enabled
- **Filename**: match each SVG filename under `notes/`
- **Content**: 基于页面内容的口语化讲稿，不补充页面外事实
- **Total duration**: 约 3 分钟
- **Notes style**: formal-conversational
- **Presentation purpose**: 汇报并记录本年度科研工作成果
