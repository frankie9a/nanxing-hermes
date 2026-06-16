# Kimi write_file JSON 截断问题完整记录

> 日期：2026-06-14
> 任务：黄金+富氢水业务体系总体规划方案（68K 字符/964 行）
> 模型：kimi-for-coding (Kimi K2.7 Code)
> Codex CLI：v0.139
> 代理：Moon Bridge (:8790)

## 复现条件

1. 派工 prompt 要求生成超长文档（8 章、预估 60K+ 字符）
2. 使用 kimi-for-coding 模型
3. Codex CLI 以 `codex exec < task.txt` 方式执行
4. kim 在响应中生成 write_file 工具调用，content 字段作为 JSON 字符串值

## 错误日志

连续 5 轮请求，每轮输出 8192 tokens，但每轮末尾都报错：

```
ERROR codex_core::tools::router: error=failed to parse function arguments: EOF while parsing a string at line 1 column 31175
ERROR codex_core::tools::router: error=failed to parse function arguments: EOF while parsing a string at line 1 column 32526
ERROR codex_core::tools::router: error=failed to parse function arguments: EOF while parsing a string at line 1 column 31026
ERROR codex_core::tools::router: error=failed to parse function arguments: EOF while parsing a string at line 1 column 35197
ERROR codex_core::tools::router: error=failed to parse function arguments: EOF while parsing a string at line 1 column 30258
```

最终进程 exit code 124（timeout 600s），输出文件不存在。

## Moon Bridge 日志同期记录

```
15:37:30 流式请求完成 output_tokens=71    ← 第 1 轮短回复（初步分析）
15:39:11 流式请求完成 output_tokens=8192   ← 第 2 轮（达到上限）
15:40:57 流式请求完成 output_tokens=8192   ← 第 3 轮
15:42:30 流式请求完成 output_tokens=8192   ← 第 4 轮
15:44:07 流式请求完成 output_tokens=8192   ← 第 5 轮
```

每轮都达到 8192 token 输出上限，表明 kimi 在尽全力生成内容，但 Codex 端解析失败。

## 根因分析

```
kimi 生成超长 write_file 调用
  → Codex CLI 将 LLM 响应解析为工具调用 JSON
  → write_file 的 content 字段含 60K+ 字符，作为单行 JSON 字符串值
  → Codex 的 Rust JSON 解析器（基于 serde_json）遇到 30K+ 位置的截断
  → "EOF while parsing a string at line 1 column 31175"
  → 工具调用被丢弃 → Codex 重试请求 → kimi 再次生成 → 再次失败
```

问题出在两个层面：
1. **kimi 侧**：倾向于一次性生成完整内容，导致单次工具调用的 content 过大
2. **Codex 侧**：JSON 解析器对流式响应中的超长字符串处理有截断问题

## 解决方案

### 方案 A：分章逐一生成+写入（推荐）

在派工 prompt 中明确：

```markdown
## 执行顺序（逐章生成，每章生成后立即写入）

### 第 1 步：读取所有源文件
### 第 2 步：生成并写入 → 第一章
### 第 3 步：生成并写入 → 第二章（追加到文件）
...
每章控制在 5000-8000 字符之间。每步写入后验证 `wc -l`。
```

### 方案 B：Shell heredoc 写入（kimi 自动采用）

kimi 在第 2 轮自动学会了用 shell heredoc：

```bash
cat >> output.md << 'EOF'
...章节内容...
EOF
```

这完全避开了 write_file 工具的 JSON 大小限制。可在派工 prompt 中显式建议：

```markdown
建议用 shell 命令追加写入文件，格式：
cat >> /path/to/output.md << 'HEREDOC_END'
...本章内容...
HEREDOC_END
```

### 方案 C：预估自动分段

派工前检查：预估输出量 > 20KB → 自动启用分章或 heredoc 策略。

预估公式：章节数 × 3000-5000 字/章

## 与陷阱 K 的区别

| 陷阱 | 症状 | 根因 | 修复位置 |
|------|------|------|----------|
| K（僵死） | 进程 CPU→0%，无输出不报错 | Moon Bridge 无 HTTP 超时 | systemd 配置 |
| L（截断） | 进程活跃但 write_file 连续失败，exit 124 | kimi 单次 content > 30K，JSON 解析 EOF | 派工 prompt 策略 |
