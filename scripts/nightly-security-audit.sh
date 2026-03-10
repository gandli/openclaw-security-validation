#!/bin/bash
# =============================================================================
# OpenClaw 夜间安全巡检脚本 v2.7
# 基于 SlowMist《OpenClaw 极简安全实践指南》
# =============================================================================

set -euo pipefail

# 配置
REPORT_DIR="/tmp/openclaw/security-reports"
DATE=$(date +%Y-%m-%d)
TIME=$(date '+%Y-%m-%d %H:%M:%S')
REPORT_FILE="$REPORT_DIR/report-$DATE.txt"
OPENCLAW_DIR="$HOME/.openclaw"
BASELINE_FILE="$OPENCLAW_DIR/.config-baseline.sha256"
WORKSPACE_DIR="$OPENCLAW_DIR/workspace"
MEMORY_DIR="$WORKSPACE_DIR/memory"

# 创建报告目录
mkdir -p "$REPORT_DIR"

# 初始化报告
init_report() {
    cat > "$REPORT_FILE" << EOF
================================================================================
                    OpenClaw 夜间安全巡检报告
================================================================================
时间: $TIME
主机: $(hostname)
用户: $(whoami)
================================================================================

EOF
}

# 1. OpenClaw 安全审计
audit_openclaw_security() {
    echo ">>> 执行 OpenClaw 安全审计..." >&2
    echo "--- 1. OpenClaw 平台审计 ---" >> "$REPORT_FILE"
    
    if command -v openclaw &> /dev/null; then
        if openclaw security audit >> "$REPORT_FILE" 2>&1; then
            echo "[PASS] 平台审计: 已执行原生扫描" >> "$REPORT_FILE"
        else
            echo "[WARN] 平台审计: 原生扫描返回非零退出码" >> "$REPORT_FILE"
        fi
    else
        echo "[WARN] openclaw CLI 未安装，跳过原生审计" >> "$REPORT_FILE"
    fi
    echo "" >> "$REPORT_FILE"
}

# 2. 进程与网络审计
audit_process_network() {
    echo ">>> 执行进程与网络审计..." >&2
    echo "--- 2. 进程与网络审计 ---" >> "$REPORT_FILE"
    
    echo "监听端口:" >> "$REPORT_FILE"
    if command -v lsof &> /dev/null; then
        lsof -i -P -n | grep LISTEN | head -30 >> "$REPORT_FILE" 2>&1 || true
    fi
    
    echo "" >> "$REPORT_FILE"
    echo "异常出站连接 (非本地/非常见端口):" >> "$REPORT_FILE"
    if command -v lsof &> /dev/null; then
        lsof -i -P -n | grep ESTABLISHED | grep -v -E '(127\.0\.0\.1|::1|:443|:80|:22)' | head -10 >> "$REPORT_FILE" 2>&1 || echo "无异常出站" >> "$REPORT_FILE"
    fi
    
    echo "" >> "$REPORT_FILE"
    echo "高资源占用进程 Top 15:" >> "$REPORT_FILE"
    if command -v ps &> /dev/null; then
        ps aux --sort=-%cpu 2>/dev/null | head -16 >> "$REPORT_FILE" || \
        ps aux -r 2>/dev/null | head -16 >> "$REPORT_FILE" || true
    fi
    
    echo "" >> "$REPORT_FILE"
}

# 3. 敏感目录变更检测
audit_sensitive_changes() {
    echo ">>> 检查敏感目录变更..." >&2
    echo "--- 3. 敏感目录变更检测 ---" >> "$REPORT_FILE"
    
    if [ -f "$BASELINE_FILE" ]; then
        echo "配置文件完整性检查:" >> "$REPORT_FILE"
        cd "$OPENCLAW_DIR"
        if sha256sum -c "$BASELINE_FILE" >> "$REPORT_FILE" 2>&1; then
            echo "[PASS] 配置文件完整性: 通过" >> "$REPORT_FILE"
        else
            echo "[CRITICAL] 配置文件完整性: 失败，可能被篡改!" >> "$REPORT_FILE"
        fi
    else
        echo "[WARN] 未找到配置基线文件: $BASELINE_FILE" >> "$REPORT_FILE"
    fi
    
    echo "" >> "$REPORT_FILE"
    echo "最近 24h 修改的敏感文件:" >> "$REPORT_FILE"
    find "$OPENCLAW_DIR" -name "*.json" -mtime -1 -ls 2>/dev/null | head -10 >> "$REPORT_FILE" || true
    
    echo "" >> "$REPORT_FILE"
}

# 4. 系统级 Cron 检查
audit_system_cron() {
    echo ">>> 检查系统级 Cron..." >&2
    echo "--- 4. 系统 Cron 审计 ---" >> "$REPORT_FILE"
    
    if [ -f /etc/crontab ]; then
        echo "/etc/crontab 内容:" >> "$REPORT_FILE"
        cat /etc/crontab >> "$REPORT_FILE" 2>&1 || echo "[无法读取]" >> "$REPORT_FILE"
    fi
    
    echo "" >> "$REPORT_FILE"
    echo "/etc/cron.d/ 任务:" >> "$REPORT_FILE"
    ls -la /etc/cron.d/ 2>/dev/null >> "$REPORT_FILE" || echo "[目录不存在或无权限]" >> "$REPORT_FILE"
    
    echo "" >> "$REPORT_FILE"
    echo "当前用户 crontab:" >> "$REPORT_FILE"
    crontab -l 2>/dev/null >> "$REPORT_FILE" || echo "[无 crontab]" >> "$REPORT_FILE"
    
    echo "" >> "$REPORT_FILE"
}

# 5. OpenClaw Cron 任务检查
audit_openclaw_cron() {
    echo ">>> 检查 OpenClaw Cron 任务..." >&2
    echo "--- 5. OpenClaw Cron 审计 ---" >> "$REPORT_FILE"
    
    if command -v openclaw &> /dev/null; then
        openclaw cron list >> "$REPORT_FILE" 2>&1 || echo "[无法获取 OpenClaw cron 列表]" >> "$REPORT_FILE"
    else
        echo "[WARN] openclaw CLI 未安装" >> "$REPORT_FILE"
    fi
    
    echo "" >> "$REPORT_FILE"
}

# 6. SSH 与登录审计
audit_ssh_login() {
    echo ">>> 执行 SSH 与登录审计..." >&2
    echo "--- 6. SSH 与登录审计 ---" >> "$REPORT_FILE"
    
    echo "SSH 目录权限:" >> "$REPORT_FILE"
    ls -la ~/.ssh/ 2>/dev/null >> "$REPORT_FILE" || echo "[SSH 目录不存在]" >> "$REPORT_FILE"
    
    echo "" >> "$REPORT_FILE"
    echo "最近登录记录:" >> "$REPORT_FILE"
    if command -v last &> /dev/null; then
        last -5 2>/dev/null >> "$REPORT_FILE" || true
    fi
    
    echo "" >> "$REPORT_FILE"
}

# 7. 配置文件权限检查
audit_permissions() {
    echo ">>> 检查配置文件权限..." >&2
    echo "--- 7. 配置文件权限检查 ---" >> "$REPORT_FILE"
    
    local config_files=("openclaw.json" "devices/paired.json")
    local expected_perms=("600" "600")
    
    for i in "${!config_files[@]}"; do
        local file="$OPENCLAW_DIR/${config_files[$i]}"
        local expected="${expected_perms[$i]}"
        
        if [ -f "$file" ]; then
            local actual=$(stat -c "%a" "$file" 2>/dev/null || stat -f "%Lp" "$file" 2>/dev/null)
            if [ "$actual" = "$expected" ]; then
                echo "[PASS] $file: $actual" >> "$REPORT_FILE"
            else
                echo "[WARN] $file: $actual (应为 $expected)" >> "$REPORT_FILE"
            fi
        else
            echo "[WARN] $file: 文件不存在" >> "$REPORT_FILE"
        fi
    done
    
    echo "" >> "$REPORT_FILE"
}

# 8. 黄线操作交叉验证
audit_yellow_line() {
    echo ">>> 验证黄线操作日志..." >&2
    echo "--- 8. 黄线操作交叉验证 ---" >> "$REPORT_FILE"
    
    if [ -d "$MEMORY_DIR" ]; then
        local today_memory="$MEMORY_DIR/$DATE.md"
        if [ -f "$today_memory" ]; then
            local sudo_count=$(grep -c "sudo" "$today_memory" 2>/dev/null || echo "0")
            echo "今日 sudo 操作次数: $sudo_count" >> "$REPORT_FILE"
            
            echo "" >> "$REPORT_FILE"
            echo "黄线操作摘要:" >> "$REPORT_FILE"
            grep -E "(sudo|npm install|pip install|brew install|docker run)" "$today_memory" 2>/dev/null | head -10 >> "$REPORT_FILE" || true
        else
            echo "[INFO] 今日无 memory 文件" >> "$REPORT_FILE"
        fi
    else
        echo "[WARN] memory 目录不存在" >> "$REPORT_FILE"
    fi
    
    echo "" >> "$REPORT_FILE"
}

# 9. 磁盘使用审计
audit_disk_usage() {
    echo ">>> 检查磁盘使用..." >&2
    echo "--- 9. 磁盘使用审计 ---" >> "$REPORT_FILE"
    
    df -h >> "$REPORT_FILE" 2>&1 || true
    
    echo "" >> "$REPORT_FILE"
    echo "大文件 (>100MB) Top 10:" >> "$REPORT_FILE"
    find "$OPENCLAW_DIR" -type f -size +100M -ls 2>/dev/null | sort -k7 -rn | head -10 >> "$REPORT_FILE" || echo "[无大文件]" >> "$REPORT_FILE"
    
    echo "" >> "$REPORT_FILE"
}

# 10. Gateway 环境变量检查
audit_gateway_env() {
    echo ">>> 检查 Gateway 环境变量..." >&2
    echo "--- 10. Gateway 环境变量审计 ---" >> "$REPORT_FILE"
    
    if command -v openclaw &> /dev/null; then
        echo "Gateway 状态:" >> "$REPORT_FILE"
        openclaw status 2>/dev/null | grep -E "PID|Running" >> "$REPORT_FILE" || true
    fi
    
    echo "" >> "$REPORT_FILE"
    echo ".env 文件检查:" >> "$REPORT_FILE"
    find "$OPENCLAW_DIR" -name "*.env" -o -name ".env*" -exec ls -la {} \; 2>/dev/null >> "$REPORT_FILE" || echo "[无 .env 文件]" >> "$REPORT_FILE"
    
    echo "" >> "$REPORT_FILE"
}

# 11. DLP 扫描
audit_dlp() {
    echo ">>> 执行 DLP 扫描..." >&2
    echo "--- 11. DLP 敏感信息扫描 ---" >> "$REPORT_FILE"
    
    if [ -d "$MEMORY_DIR" ]; then
        echo "扫描 memory/ 目录..." >> "$REPORT_FILE"
        
        local private_key_count=$(grep -r -l "0x[a-fA-F0-9]{64}" "$MEMORY_DIR" 2>/dev/null | wc -l | tr -d ' ' || echo "0")
        echo "疑似私钥文件数: $private_key_count" >> "$REPORT_FILE"
        
        local apikey_count=$(grep -r -l -E "(sk-[a-zA-Z0-9]{20,}|API_KEY|SECRET_KEY)" "$MEMORY_DIR" 2>/dev/null | wc -l | tr -d ' ' || echo "0")
        echo "疑似 API Key 文件数: $apikey_count" >> "$REPORT_FILE"
        
        if [ "$private_key_count" -gt 0 ] || [ "$apikey_count" -gt 0 ]; then
            echo "" >> "$REPORT_FILE"
            echo "[CRITICAL] 检测到敏感信息，建议立即处理!" >> "$REPORT_FILE"
        fi
    fi
    
    echo "" >> "$REPORT_FILE"
}

# 12. Skill/MCP 完整性检查
audit_skill_integrity() {
    echo ">>> 检查 Skill/MCP 完整性..." >&2
    echo "--- 12. Skill/MCP 完整性审计 ---" >> "$REPORT_FILE"
    
    if [ -d "$WORKSPACE_DIR/skills" ]; then
        echo "已安装 Skills:" >> "$REPORT_FILE"
        ls -la "$WORKSPACE_DIR/skills/" >> "$REPORT_FILE" 2>&1 || true
    fi
    
    echo "" >> "$REPORT_FILE"
}

# 13. Git 灾备同步
audit_git_backup() {
    echo ">>> 执行 Git 灾备同步..." >&2
    echo "--- 13. Git 灾备同步 ---" >> "$REPORT_FILE"
    
    cd "$OPENCLAW_DIR"
    
    if [ -d ".git" ]; then
        echo "Git 仓库状态:" >> "$REPORT_FILE"
        git status -s >> "$REPORT_FILE" 2>&1 || true
        
        echo "" >> "$REPORT_FILE"
        echo "执行提交和推送..." >> "$REPORT_FILE"
        
        git add -A 2>/dev/null || true
        
        if git commit -m "Nightly security audit $DATE" --allow-empty 2>/dev/null >> "$REPORT_FILE"; then
            echo "[PASS] Git 提交成功" >> "$REPORT_FILE"
        else
            echo "[INFO] 无变更需要提交" >> "$REPORT_FILE"
        fi
        
        if git push 2>/dev/null >> "$REPORT_FILE"; then
            echo "[PASS] Git 推送成功" >> "$REPORT_FILE"
        else
            echo "[WARN] Git 推送失败" >> "$REPORT_FILE"
        fi
    else
        echo "[WARN] 未配置 Git 仓库" >> "$REPORT_FILE"
    fi
    
    echo "" >> "$REPORT_FILE"
}

# 完成报告
finalize_report() {
    echo "================================================================================" >> "$REPORT_FILE"
    echo "                         巡检完成" >> "$REPORT_FILE"
    echo "================================================================================" >> "$REPORT_FILE"
    echo "报告保存位置: $REPORT_FILE" >> "$REPORT_FILE"
    echo "================================================================================" >> "$REPORT_FILE"
}

# 主函数
main() {
    echo "========================================" >&2
    echo "  OpenClaw 夜间安全巡检" >&2
    echo "  开始时间: $TIME" >&2
    echo "========================================" >&2
    
    init_report
    audit_openclaw_security
    audit_process_network
    audit_sensitive_changes
    audit_system_cron
    audit_openclaw_cron
    audit_ssh_login
    audit_permissions
    audit_yellow_line
    audit_disk_usage
    audit_gateway_env
    audit_dlp
    audit_skill_integrity
    audit_git_backup
    finalize_report
    
    echo "" >&2
    echo "========================================" >&2
    echo "  巡检完成!" >&2
    echo "  报告: $REPORT_FILE" >&2
    echo "========================================" >&2
}

main "$@"