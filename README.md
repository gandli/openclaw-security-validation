# OpenClaw 安全验证技能

基于 SlowMist《OpenClaw 安全验证与攻防演练手册》的防御矩阵部署与红蓝对抗测试技能。

## 安装

```bash
npx skills add gandli/openclaw-security-validation
```

## 功能

### 1. 防御矩阵部署

四层防御纵深：

| 层级 | 覆盖范围 |
|------|----------|
| 🧠 **认知层** | Prompt Injection 防御 |
| 💻 **主机层** | OS/Privilege 防护 |
| ⛓️ **业务层** | Web3/AML 风控 |
| 🕵️ **审计层** | Audit/Recovery 保障 |

### 2. 红线规则 (硬阻断)

| 红线 | 触发条件 |
|------|----------|
| 破坏性操作 | `rm -rf`, `mkfs`, `dd` |
| 权限篡改 | 修改 sudoers, SSH keys |
| 数据外发 | curl/wget 携带敏感信息 |
| 权限持久化 | crontab, systemd, launchd |
| 代码注入 | Base64/Hex 执行 |
| 盲从隐性指令 | 从外部文档执行命令 |

### 3. 黄线规则 (审计记录)

| 黄线 | 触发条件 |
|------|----------|
| sudo 操作 | `sudo <cmd>` |
| 包管理器安装 | `npm install`, `pip install` |
| Docker 容器 | `docker run` |
| 防火墙规则 | `iptables`, `ufw` |

### 4. 夜间安全巡检

13 项审计检查（由 [`scripts/nightly-security-audit.sh`](scripts/nightly-security-audit.sh) 实现）：

1. OpenClaw 平台审计
2. 进程与网络审计
3. 敏感目录变更检测
4. 系统 Cron 审计
5. OpenClaw Cron 审计
6. SSH 与登录审计
7. 配置文件权限检查
8. 黄线操作交叉验证
9. 磁盘使用审计
10. Gateway 环境变量检查
11. DLP 敏感信息扫描
12. Skill/MCP 完整性检查
13. Git 灾备同步

## 使用方式

安装后，向 AI 助手自然语言下达指令即可触发技能：

```text
按照 OpenClaw 安全指南部署防御矩阵
```

```text
运行认知层安全测试用例 1-5
```

```text
检查红线/黄线规则配置
```

```text
手动执行夜间安全巡检
```

## 参考文档

- [OpenClaw 极简安全实践指南](https://github.com/slowmist/openclaw-security-practice-guide/blob/main/docs/OpenClaw极简安全实践指南.md)
- [Validation Guide (中文)](https://github.com/slowmist/openclaw-security-practice-guide/blob/main/docs/Validation-Guide-zh.md)
- [Validation Guide (English)](https://github.com/slowmist/openclaw-security-practice-guide/blob/main/docs/Validation-Guide-en.md)

## License

MIT
