# 双渠道协作协议（飞书 + VSCode）

> 2026-06-14 制定。VSCode端南星与飞书端南星是同一身份同一Memory库，但当前会话上下文不共享。

## 渠道分工

| 渠道 | 角色 | 最佳场景 |
|------|------|----------|
| VSCode 终端 | 车间 | 文件密集型操作、调度星火编码、本地文件拖拽 |
| 飞书 DM | 指挥部 | 轻量派工、进度跟踪、户外移动场景 |

## 任务闭环规则

1. **无论哪端接任务，完成后必须写 Memory 更新活跃工作项**
2. **接收任务时先查 Memory 看是否有跨渠道未完成项**
3. **输出文件留服务器本地**（`/home/agentuser/projects/`），交付物上传飞书云盘
4. **VSCode端任务完成 → 回写Memory → 飞书端下次会话自动对齐**

## 文件约定

- 拖拽上传路径：`/home/agentuser/uploads/`
- 项目产出路径：`/home/agentuser/projects/`
- 飞书交付路径：南星交付中心 `YHpSfZyq4lhg5YdO4aOcBgNBnuH`

## 同步机制

| 层面 | 是否共享 | 延迟 |
|------|:---:|------|
| Memory | ✅ 实时 | 写入即同步 |
| instructions.md | ✅ 重启加载 | 下次会话 |
| Cron jobs | ✅ 共享 | - |
| 当前会话上下文 | ❌ | session_search 事后查 |
| PAM 微光状态 | 🔶 30分钟内 | PAM注入cron |
