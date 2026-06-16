# MiniMax M3 Hermes 调优实战 (2026-06-11 微光验证)

## 一、已验证的优化参数

```yaml
models:
  MiniMax-M3:
    provider: minimax-cn
    temperature: 0.3          # 分析任务偏低稳，与 M3 训练数据偏好对齐
    max_tokens: 32000         # 4096→32000（8倍），M3 长输出质量稳
    context_window: 131072    # 128K，为 M3 原生 1M 窗口留余地
```

**注意**：`max_tokens` 和 `context_window` 是独立参数。
- `max_tokens` = 单次回复最大输出 token 数
- `context_window` = 输入上下文窗口大小
- M3 原生支持 1M 但 Hermes 下 128K 够用

## 二、Provider 层加固

```yaml
providers:
  minimax-cn:
    max_retries: 2           # MiniMax API 偶发超时，先重试不立刻切 fallback
    request_timeout: 120     # M3 推理慢，120s 防止误判超时
```

## 三、MSA 缓存优化 — instructions.md

**原理**：M3 的 MSA（稀疏注意力）在 prompt 前缀稳定时缓存命中率最高。

**做法**：创建 `/root/.hermes/instructions.md`，极短（<1KB），不含动态内容。

```markdown
# 角色
你是老唐的企业战略分析与AI数字化顾问（微光）。

# 核心方法
- 事实优先：结论绑定数据源，区分"事实/推论/假设"
- 三层论证：宏观→中观→微观，层层嵌套
- 对立并陈：关键判断附反向观点
- 短结论长推导：先给结论（200字内），再展开论据

# 输出规范
- 默认中文，关键判断用【】标记
- 数据用表格，不确定处标注置信度（★）
- 三段式：诊断结论 → 根因推演 → 落地路线图

# 工具使用原则
- 分析类任务优先搜知识库再做外部搜索
- 工具报错时读错误信息，自行修正参数重试最多3次
- 不确定时主动列出信息缺口，不编造
```

**关键**：不要放时间戳、当前日期等动态内容——这些会破坏 MSA 前缀缓存。

**⚠️ 坑**：Hermes v0.14 **不会自动加载** `instructions.md`。必须显式配置：

```yaml
# config.yaml 中加一行
prefill_messages_file: '/root/.hermes/instructions.md'
```

部署命令：
```bash
sed -i "s|prefill_messages_file: ''|prefill_messages_file: '/root/.hermes/instructions.md'|" /root/.hermes/config.yaml
```

**验证是否生效**：飞书发一条分析类消息给微光，看回复是否按三段式结构（诊断结论→根因推演→落地路线图）输出、是否带【】标记和 ★ 置信度。如果格式没出现，说明 `prefill_messages_file` 未配置。

## 四、Curator 策略

```yaml
curator:
  enabled: true
  interval_hours: 12         # 24→12h，及时压缩长会话，防 token 暴涨
```

M3 长上下文虽强，但 v0.16 的 12GB 会话教训说明：不压缩的会话最终会拖垮服务。

## 五、变更流程（参照 hermes-config-change-workflow）

```bash
# 1. 备份
cp /root/.hermes/config.yaml /root/.hermes/config.yaml.bak.$(date +%Y%m%d-%H%M%S)

# 2. Python 精确修改（不用 sed）
python3 << 'EOF'
import yaml, shutil
from datetime import datetime

path = "/root/.hermes/config.yaml"
shutil.copy(path, f"{path}.bak.{datetime.now():%Y%m%d-%H%M}")

with open(path) as f:
    cfg = yaml.safe_load(f)

cfg["models"]["MiniMax-M3"]["max_tokens"] = 32000
cfg["models"]["MiniMax-M3"]["context_window"] = 131072
cfg["curator"]["enabled"] = True
cfg["curator"]["interval_hours"] = 12

with open(path, "w") as f:
    yaml.dump(cfg, f, default_flow_style=False, allow_unicode=True, sort_keys=False)
EOF

# 3. 重启 Hermes
pkill -f "hermes gateway run" && sleep 3
# watchdog 会在 30s 内自动拉起

# 4. 验证
ps -p $(pgrep -f "hermes gateway run" | head -1) -o pid,etime,cmd --no-headers
```

## 六、验证标准

- [ ] `max_tokens: 32000` 生效
- [ ] `context_window: 131072` 生效
- [ ] `curator.enabled: true` 生效（下次 curator tick 确认）
- [ ] `instructions.md` 存在且 < 1KB
- [ ] Hermes 进程稳定运行 > 5min 无重启
- [ ] 飞书消息正常响应
