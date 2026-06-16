# MiniMax M3 Hermes 优化参考

> 来源：2026-06-11 微光 M3 优化实践
> 适用：Hermes v0.14+，MiniMax M3 作为默认模型

## 推荐参数配置

```yaml
models:
  MiniMax-M3:
    provider: minimax-cn
    temperature: 0.3          # 分析类任务偏低，代码任务可到 0.1
    max_tokens: 32000         # 充分释放 M3 长输出优势（默认 4096 太短）
    context_window: 131072    # M3 支持 1M，Hermes 下 128K 够用

providers:
  minimax-cn:
    api_key: sk-cp-...        # Token Plan key
    base_url: https://api.minimaxi.com/v1
    default_model: MiniMax-M3
    max_retries: 2            # API 偶发超时不立刻切 fallback
    request_timeout: 120      # M3 推理慢，给足时间
```

## MSA 缓存优化

MiniMax M3 使用 MSA（MiniMax Sparse Attention），通过 Top-K 路由器动态选择 KV 块。核心原则：

**前缀稳定性 > 一切**。动态内容（时间戳、用户消息）放尾部，静态内容（角色、方法论、输出规范）固定在前。

### Hermes 实现方式

```yaml
prefill_messages_file: '/root/.hermes/instructions.md'
```

`instructions.md` 内容要求：
- **短**：800~1000 字节，给对话上下文留空间
- **稳**：不含时间戳、动态变量、会话 ID
- **结构化**：角色定义 + 方法论 + 输出格式 + 工具使用原则

### 示例 instructions.md

```markdown
# 角色
你是老唐的企业战略分析与AI数字化顾问（微光）。服务于集团战略决策，专长行业研究、竞品分析、AI转型规划。

# 核心方法
- **事实优先**：结论绑定数据源，区分"事实/推论/假设"
- **三层论证**：宏观→中观→微观，层层嵌套
- **对立并陈**：关键判断附反向观点
- **短结论长推导**：先给结论（200字内），再展开论据

# 输出规范
- 默认中文，关键判断用【】标记
- 数据用表格，不确定处标注置信度（★）
- 三段式：诊断结论 → 根因推演 → 落地路线图

# 工具使用原则
- 分析类任务优先搜知识库再做外部搜索
- 工具报错时读错误信息，自行修正参数重试最多3次
- 不确定时主动列出信息缺口，不编造
```

## curator 配合

```yaml
curator:
  enabled: true
  interval_hours: 12          # Token Plan 固定月费下压缩会话防暴涨
  min_idle_hours: 2
```

## 验证方法

飞书端发分析类消息（如"分析一下新能源汽车行业当前最大的风险点"），检查：
- 是否有风险分层（🔴🟡🟢）
- 是否有置信度标注（★ 或文字说明）
- 是否有具体观察指标和数据引用
- 是否三段式结构（诊断→根因→路线图）

注意：M3 是推理模型，不会死板照抄格式标签（如【】→ 可能输出 emoji 替代），但只要结构和方法论到位，优化即生效。
