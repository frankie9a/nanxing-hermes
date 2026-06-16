# 变更管理记录模板

## 变更信息

| 字段 | 内容 |
|------|------|
| 变更日期 | YYYY-MM-DD HH:MM |
| 变更类型 | 配置修改 / 版本升级 / 模型切换 / 其他 |
| 执行人 | 南星 |
| 确认人 | 老唐 |
| 影响面 | Gateway / CLI / 配置文件 / 全部 |
| 是否需要重启 | 是 / 否 |

## 变更前检查清单

- [ ] 已完成备份（`bash ~/.hermes/scripts/nanxing_backup.sh`）
- [ ] 已确认当前服务状态正常（`systemctl is-active hermes-nanxing`）
- [ ] 已确认无业务用户高峰活动
- [ ] 已获得用户确认

## 变更内容

```
详细描述变更内容...
```

## 执行过程

```bash
# 执行的命令记录
```

## 验证结果

- [ ] Gateway 状态正常（`systemctl status hermes-nanxing`）
- [ ] CLI 版本正常（`hermes --version`）
- [ ] 发送测试消息验证飞书/企微通道正常
- [ ] 日志无异常错误

## 回滚方案

如果变更失败：
1. 恢复配置：`cp ~/.hermes/backup/auto_xxx/config.yaml ~/.hermes/config.yaml`
2. 重启服务：`sudo systemctl restart hermes-nanxing`
3. 验证恢复：发送测试消息

## 变更后总结

| 项目 | 状态 |
|------|------|
| 服务可用性 | 正常 / 异常 |
| 性能影响 | 无 / 轻微 / 显著 |
| 用户反馈 | 良好 / 一般 / 差 |
| 后续跟进 | 无 / 需要调整 / 需要回滚 |
