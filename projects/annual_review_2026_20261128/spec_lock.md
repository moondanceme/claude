<!-- ppt-master-schema: spec-lock/v1 -->
# Execution Lock

## canvas
- viewBox: 0 0 1280 720
- format: PPT 16:9

## communication
- primary_language: zh-Hans-CN
- audience: 科室及医院领导、同事
- objective: 汇报本年度科研工作，让观众快速了解四类成果及各项目所处阶段
- core_message: 2026 年科研工作全面推进：省级课题立项、2 项 GCP 任 Sub-I、4 项院内研究、论文比赛一等奖
- consumption_mode: balanced

## mode
- mode: custom
- mode_references: briefing
- mode_behavior: 主题式标题加一句判断性副标题；按成果类别平铺，权重均衡，以项目—角色—阶段三要素扫描式呈现。

## visual_style
- visual_style: custom
- visual_style_references: swiss-minimal
- visual_style_behavior: 严格网格对齐和干净留白；深蓝为结构色，金色细线与小标记做分区与强调；直角为主、小圆角标签；关键数字放大；无装饰纹理。

## colors
- background: #FFFFFF
- secondary_bg: #F3F5F9
- primary: #1A3A6B
- accent: #C9962B
- secondary_accent: #4A7BB5
- body_text: #1D2430
- secondary_text: #5B6578
- divider: #D9DEE7

## typography
- font_family: "Microsoft YaHei", Arial, sans-serif
- title_family: "Microsoft YaHei", Arial, sans-serif
- body_family: "Microsoft YaHei", Arial, sans-serif
- body: 22
- title: 36
- subtitle: 26
- lead: 24
- annotation: 17
- footnote: 13
- display: 52

## icons
- library: tabler-outline
- stroke_width: 2
- inventory: tabler-outline/certificate, tabler-outline/award, tabler-outline/trophy, tabler-outline/flask, tabler-outline/microscope, tabler-outline/building-hospital, tabler-outline/robot, tabler-outline/users, tabler-outline/clipboard-check, tabler-outline/lungs, tabler-outline/file-certificate, tabler-outline/database

## images
- p03: images/award_certificate_upright.jpg | source=user | crop=no-crop

## page_rhythm
- P01: dense
- P02: dense
- P03: dense

## pptx_structure
- mode: flat

## forbidden
- `mask`, `<style>`, `class`, external CSS, `<foreignObject>`, `textPath`, `@font-face`, `<animate*>`, `<set>`, `<script>` / event attributes, `<iframe>`
- HTML named entities in text; write typography as raw Unicode and escape XML reserved characters
