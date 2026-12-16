# 已知陷阱与对策

> 换台电脑跑不通，多半是撞上这几条。每条都有对策，别用"重启试试"顶。

| # | 陷阱 | 现象 | 对策 |
|---|---|---|---|
| 1 | 画布未落稳就连线 | `sch_PrimitiveWire.create` 失败或静默丢线 | `openDocument` 后先 `sch_Document.waitForAllDocsConsistent` |
| 2 | 工程切换静默失败 | 已有工程打开时 `dmt_Project.openProject` 返回 `false`，后续写入落到旧工程 | 建完回读 `getCurrentProjectInfo` 校验工程 UUID |
| 3 | 异步刷新约 1 秒 | 写完立刻读网表/DRC 拿到旧快照 | 用官方四个等待屏障，禁止固定 `sleep` |
| 4 | 直接改 `.eprj3` | 编辑器与磁盘双向同步，工程损坏 | 只走 Source API |
| 5 | 命令行 32KB 上限 | 长脚本被截断 | 走 `--code-file`，不要塞 `--code` |
| 6 | PowerShell 抓不到 stdout | 输出为空、看起来像没执行 | `\| Out-String` 或 `\| Set-Content -Encoding UTF8` |
| 7 | `batchSearchDevices` 本机不可用 | 返回后端异常 `result.lists is not an array` | 降级为 `searchByProperties` + `getByLcscIds` |
| 8 | 关键词模糊检索不可信 | 搜 `10k 0603` 返回排阻、电位器甚至社区伪编号 `C99xxxxxxx` | 一律用立创 C 编号精确检索 |
| 9 | 器件库元数据不一致 | 同类电阻 `Name` 为 `={Value}`，电容为固定型号，持续报 `ATTRMATCHCODE` | 归为 `platform` 类告警，写入出厂报告，不阻塞放行 |
| 10 | `getAllProjectsUuid()` 返回 0 | 半离线本地工程不在列表中 | 不要用它枚举工程 |

## 复现验证

```powershell
lceda-pro open --headless true | Out-String
lceda-pro invoke --session <SESSION_ID> --code-file "<绝对路径>\verify\run_verify.js" --timeout 300000 | Set-Content -Encoding UTF8 ".\verify\verify_result.json"
```
