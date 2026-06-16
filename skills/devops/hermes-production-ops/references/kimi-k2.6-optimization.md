# Kimi K2.6 Optimization for Hermes Agent — Nanxing Quasi-Production

## Session Anchor
- **Date**: 2026-05-26
- **Server**: Nanxing (Tencent Cloud Guangzhou)
- **Hermes Version**: v0.14.0
- **Model**: Kimi-k2.6 (provider: kimi-coding-cn, endpoint: api.moonshot.cn)
- **Context**: User requires maximizing Kimi's Agent capabilities while maintaining quasi-production stability standards.

## Kimi K2.6 Core Advantages for Agent Workloads

| Feature | Specification | Agent Benefit |
|---------|--------------|---------------|
| Architecture | MoE (1T params / 32B active) | Efficient long-context inference |
| Context Window | 256K tokens standard, 2M chars test | Full tool definitions + history in single prompt |
| OK Computer | Native autonomous Agent capability | Planning-execution-reflection loop with vision |
| Sub-Agent Parallel | 300 concurrent sub-agents | Parent agent coordinates all outputs in-context |
| Coding Endurance | 13 hours continuous | Suitable for long-running unattended tasks |

## Config Changes Applied (config.yaml)

### 1. Checkpoints (State Rollback)
```yaml
checkpoints:
  enabled: true          # was: false
  max_snapshots: 20
  max_total_size_mb: 500
```
**Rationale**: Quasi-production environment requires ability to rollback filesystem state after destructive operations.

### 2. Logging Capacity
```yaml
logging:
  level: INFO
  max_size_mb: 50        # was: 5
  backup_count: 7        # was: 3
```
**Rationale**: Production debugging requires more log history. 50MB × 7 = 350MB retention.

### 3. Search Backend
```yaml
web:
  backend: ''
  search_backend: 'searxng'   # was: ''
  extract_backend: ''
```
**Rationale**: Local SearXNG instance provides free, low-latency web search without external API dependencies.

### 4. Environment Variable
```bash
# Added to ~/.hermes/.env
SEARXNG_URL=http://127.0.0.1:8888
```

## Recommended API Parameters (for future tuning)

These are NOT hardcoded in config.yaml but should be used when calling Kimi directly:

| Parameter | Agent Tool Use | Creative Gen | Code Gen |
|-----------|---------------|--------------|----------|
| temperature | **0.1 - 0.3** | 0.6 - 0.8 | 0.2 - 0.4 |
| top_p | 0.7 - 0.9 | 0.9 - 1.0 | 0.8 - 0.95 |
| max_tokens | **4096 - 8192** | 2048 - 4096 | 8192 - 16384 |

**System Prompt Best Practices**:
- Explicitly declare agent role, available tools, output format requirements
- Use structured formats (JSON Schema / ReAct) for tool calling logic
- Emphasize Chain-of-Thought and Reflection requirements
- Embed high-quality Few-shot examples leveraging the 256K context window

## Long Context Maximization Strategies

1. **Short-term memory inline**: Keep full tool definitions + execution history in context, reduce RAG dependency
2. **Parent agent coordination**: Maintain multiple sub-agent outputs in a single parent context for unified integration
3. **Self-correction loop**: Add reflection step in agent loop when tool calls fail
4. **Parallel tool calling**: Enable if framework supports it (Hermes v0.14.0 supports this)

## Risk Monitoring

| Risk | Current Mitigation |
|------|-------------------|
| Stream drop (Kimi API disconnect) | Hermes auto-retry (2/3 attempts), observed ~71s recovery |
| Response latency for business users | Consider adding MiniMax/GLM as auxiliary fallback |
| Token cost | Monitor via `hermes insights` |

## Quasi-Production Constraints

All changes above were applied **without restarting the gateway** (config hot-loaded). This aligns with the established principle:
> "Changes must be validated first, no arbitrary restarts, stability-first."

If a restart becomes necessary, follow the Pre-Change Checklist in the main SKILL.md Section D.
