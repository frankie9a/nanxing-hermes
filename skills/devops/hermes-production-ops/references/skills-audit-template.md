# Skills 审计模板

> 用于定期评估 skills 库的健康度和业务聚焦度。

## 快速扫描命令

```bash
# 1. 有效 SKILL.md 总数
find ~/.hermes/skills -maxdepth 3 -name 'SKILL.md' -not -path '*/.archive/*' -not -path '*/.curator_backups/*' -not -path '*/.hub/*' | wc -l

# 2. 按类别分布
find ~/.hermes/skills -maxdepth 3 -name 'SKILL.md' -not -path '*/.archive/*' | sed 's|^.*/skills/||' | awk -F/ '{print $1}' | sort | uniq -c | sort -rn

# 3. 总占用空间
du -sh ~/.hermes/skills

# 4. 损坏符号链接
find ~/.hermes/skills -maxdepth 2 -type l -xtype l

# 5. 嵌套重复（skills/skills/）
ls ~/.hermes/skills/skills/ 2>/dev/null

# 6. 单个 skill 大小排序
find ~/.hermes/skills -maxdepth 3 -name 'SKILL.md' -not -path '*/.archive/*' | sed 's|/SKILL.md||' | while read d; do
  size=$(du -sh "$d" 2>/dev/null | cut -f1)
  echo "$size|$(echo "$d" | sed 's|^.*/skills/||')"
done | sort -t'|' -k1 -hr | head -20
```

## 评估维度

| 维度 | 健康标准 | 检查命令 |
|------|----------|----------|
| 总量 | 30-50 个有效 skills | `wc -l` |
| 聚焦度 | >70% 与业务直接相关 | 人工分类 |
| 损坏率 | 0 个损坏链接 | `find -xtype l` |
| 重复率 | 0 个嵌套 .bak | `ls skills/skills/` |
| 空间 | <15 MB | `du -sh` |

## 清理 checklist

- [ ] 删除损坏符号链接
- [ ] 删除嵌套重复 .bak
- [ ] 备份整个 skills 目录
- [ ] 按类别移除闲置 skills
- [ ] 验证剩余 skills 数量
- [ ] 安装缺失的核心业务 skills
- [ ] 更新 memory 记录当前 skills 清单
