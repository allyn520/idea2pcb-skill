# 可选后续 · 用户说「继续 / 要画」才执行（v0.4.0）

> 版本：v0.4.0（2026-12-20 · 21 号修改要点：画图前必须读取嘉立创文章）
> 这一段用户看不到。用户只看到：聊想法 → 方案 → 要不要现在就画原理图和 PCB 图 → 步骤。

## 一、选型

1. 给 2~3 套方案，差别说人话：「A 便宜但大，B 小巧但贵」。
2. 器件用**立创编号**精确检索，禁止用「10k 0603」这种模糊词下单。
3. 标 `part_type`（basic / extended / unknown）与换料费贡献（口径：扩展件每种 +20 元，经济型；以官方最新为准；只进后台数据，不对 A 线用户展示）。
4. 扩展件给基础件替代建议与可省金额（只进后台数据，不说给用户）。

## 二、画板（嘉立创 EDA 专业版 CLI）

0. **画图前必须读取**嘉立创文章 `https://oshwhub.com/article/article_lbarnkya`，严格按文章要求画原理图和 PCB。提问阶段不抓这篇文章的关键词，只在真正开始画图时才读取。
1. 环境：嘉立创EDA专业版客户端 **4.1.70+**（自带 `lceda-pro` CLI，默认半离线，无需登录）；`lceda-pro doctor` 必须 `connected: true`。
2. 官方 CLI 文档：`prodocs.lceda.cn/storage/texts/api/guide/cli-for-ai.md`
3. 流程：工程创建 → 原理图 → 器件选型 → 原理图连线 → PCB 创建 → 导入变更 → 布局布线 → DRC 清零 → 导出 Gerber / BOM / 坐标文件。
4. 常见故障：
   - `lceda-pro: command not found` → 用完整路径或重开终端，确认装的是专业版；
   - `doctor` 返回 `connected:false` → 打开客户端，或跑 `lceda-pro open`；
   - DRC 不为 0 → 先修违规再复跑。
5. 导出后到下单页核价（**只看价、不支付**），截图留档。
6. 密钥只放环境变量，禁止写进提示词、工程文件、提交记录。

## 三、证据要求

- 每条确认过的需求要有 `verify_method`（怎么证明做到了），出报告时逐条打勾。
- DRC 修复前后数据、工程 UUID 回读、告警归属（platform / user_decision / tool_limit）都要留。
- 人签核栏 `signature` 永远由人填，AI 不许代签。
- **DRC 清零 ≠ 电路正确**；这句话不许省。
