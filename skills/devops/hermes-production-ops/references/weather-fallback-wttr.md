# wttr.in 天气数据后备方案

> 当 web_search、web_extract、SearXNG 代理等标准搜索路径全部不可用时，`wttr.in` 的 curl API 是唯一仍能工作的天气数据源（纯 HTTP，无需认证，国内可达）。

## 触发条件

以下**全部**不可用时激活此 fallback：
1. `web_search` 工具报 "No web search provider configured"
2. `web_extract` 工具报 "No web extract provider configured"
3. 微光 SearXNG 代理 (`101.32.247.135/search/search`) 超时

## API 格式

### JSON（推荐，结构化数据）

```bash
curl -s --max-time 20 "https://wttr.in/<城市英文名>?format=j1"
```

返回字段：
- `current_condition[0]`: 当前天气
  - `temp_C` / `FeelsLikeC`: 实际/体感温度
  - `humidity`: 湿度(%)
  - `weatherDesc[0].value`: 天气描述（英文，如 "Partly Cloudy"）
  - `windspeedKmph` / `winddir16Point`: 风速/风向
  - `visibility`: 能见度(km)
  - `pressure`: 气压(hPa)
  - `uvIndex`: 紫外线指数
- `weather[]`: 3天预报数组
  - `date`, `maxtempC`, `mintempC`
  - `hourly[4].weatherDesc[0].value`: 白天天气描述

### 一键解析

```bash
curl -s --max-time 15 "https://wttr.in/Kaili?format=j1" | python3 -c "
import sys,json
d=json.load(sys.stdin)
c=d['current_condition'][0]
print(f'{c[\"weatherDesc\"][0][\"value\"]} | {c[\"temp_C\"]}°C | 湿度{c[\"humidity\"]}% | {c[\"winddir16Point\"]}{c[\"windspeedKmph\"]}km/h')
for day in d['weather'][:3]:
    print(f'{day[\"date\"]}: {day[\"maxtempC\"]}-{day[\"mintempC\"]}°C {day[\"hourly\"][4][\"weatherDesc\"][0][\"value\"]}')
"
```

### 纯文本（人类可读）

```bash
curl -s "https://wttr.in/Kaili?lang=zh"
```

返回 ANSI 彩色终端格式天气预报。

## 注意事项

- 城市名用英文（Kaili, Guiyang, Beijing...），中文可能不识别
- `--max-time 20` 防止超时阻塞
- 天气描述为英文，需人工或 LLM 翻译
- 数据来源：worldweatheronline.com，精度可接受但非官方气象局数据
- 无 rate limit，无认证要求

## 实战案例

2026-06-15：老唐发来凯里天气语音查询，但录音只有沙沙声。web_search/web_extract 均不可用，微光 SearXNG 代理超时。用 `curl -s "https://wttr.in/Kaili?format=j1"` 成功获取：局部多云 27°C，湿度 64%，风速 4km/h。
