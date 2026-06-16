# web_search 不可用时的 SearXNG 搜索回退

## 场景

Hermes 的 `web_search` 工具返回 `"No web search provider configured"`，但需要做网络调研。

## 回退方法

通过 `execute_code` + Python `urllib` 调微光 SearXNG 代理：

```python
import json, urllib.request, urllib.parse

query = "关键词1 关键词2"
url = f"http://101.32.247.135/search/search?q={urllib.parse.quote(query)}&format=json"
req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
with urllib.request.urlopen(req, timeout=30) as resp:
    data = json.loads(resp.read())
    for r in data.get("results", [])[:10]:
        print(f"[{r.get('engine','?')}] {r['title']}")
        print(f"  {r['url']}")
        print(f"  {r['content'][:200]}")
```

## 多查询并行

```python
queries = ["查询A", "查询B", "查询C"]
results = {}
for q in queries:
    url = f"http://101.32.247.135/search/search?q={urllib.parse.quote(q)}&format=json"
    # ... same pattern
```

## 深度抓取

对搜索结果中的关键 URL，用 Python `urllib` 抓取页面全文：

```python
req = urllib.request.Request(url, headers={
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64)"
})
with urllib.request.urlopen(req, timeout=15) as resp:
    content = resp.read().decode('utf-8', errors='ignore')
    # 简单去标签
    import re
    text = re.sub(r'<[^>]+>', ' ', content)
    text = re.sub(r'\s+', ' ', text)[:3000]
```

## 注意事项

- SearXNG 代理地址：`http://101.32.247.135/search/search`
- 搜索引擎聚合：baidu、bing、brave、sogou、360search、presearch
- 部分结果会夹杂无关外文页面（bing 引擎），需人工过滤
- 字符上限：`print(json.dumps(...)[:8000])` 避免 execute_code 输出截断
- URL 必须 `urllib.parse.quote()` 处理中文

## 验证时机

此回退在 2026-06-13 西江苗界项目调研中实战验证，成功获取 30+ 条有效搜索结果（含百度百科、搜狐、人民网、中新网等权威来源）。
