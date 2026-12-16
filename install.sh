#!/usr/bin/env bash
# 检测区
# -------------------------------------------------------------
# 检查系统
export LANG=en_US.UTF-8

echoContent() {
    case $1 in
    # 红色
    "red")
        # shellcheck disable=SC2154
        ${echoType} "\033[31m${printN}$2 \033[0m"
        ;;
        # 天蓝色
    "skyBlue")
        ${echoType} "\033[1;36m${printN}$2 \033[0m"
        ;;
        # 绿色
    "green")
        ${echoType} "\033[32m${printN}$2 \033[0m"
        ;;
        # 白色
    "brightPurple")
        ${echoType} "\033[95m${printN}$2 \033[0m"
        ;;
    "brightGreen")
        ${echoType} "\033[92m${printN}$2 \033[0m"
        ;;
    "gold")
        ${echoType} "\033[93m${printN}$2 \033[0m"
        ;;
    "blue")
        ${echoType} "\033[94m${printN}$2 \033[0m"
        ;;
    "gray")
        ${echoType} "\033[90m${printN}$2 \033[0m"
        ;;
    "white")
        ${echoType} "\033[37m${printN}$2 \033[0m"
        ;;
    "magenta")
        ${echoType} "\033[31m${printN}$2 \033[0m"
        ;;
        # 黄色
    "yellow")
        ${echoType} "\033[33m${printN}$2 \033[0m"
        ;;
    esac
}
# 检查SELinux状态
checkCentosSELinux() {
    if command -v getenforce >/dev/null 2>&1 && [ "$(getenforce)" == "Enforcing" ]; then
        echoContent yellow "# 注意事项"
        echoContent yellow "检测到SELinux已开启，请手动关闭，教程如下"
        echoContent yellow "https://www.v2ray-agent.com/archives/1684115970026#centos-%E5%85%B3%E9%97%ADselinux"
        exit 0
    fi
}
checkSystem() {
    if [[ -n $(find /etc -name "redhat-release") ]] || grep </proc/version -q -i "centos"; then
        mkdir -p /etc/yum.repos.d

        if [[ -f "/etc/centos-release" ]]; then
            centosVersion=$(rpm -q centos-release | awk -F "[-]" '{print $3}' | awk -F "[.]" '{print $1}')

            if [[ -z "${centosVersion}" ]] && grep </etc/centos-release -q -i "release 8"; then
                centosVersion=8
            fi
        fi

        release="centos"
        installType='yum -y install'
        removeType='yum -y remove'
        #        upgrade="yum update -y --skip-broken"
        checkCentosSELinux
    elif { [[ -f "/etc/issue" ]] && grep -qi "Alpine" /etc/issue; } || { [[ -f "/proc/version" ]] && grep -qi "Alpine" /proc/version; }; then
        release="alpine"
        installType='apk add'
        upgrade="apk update"
        removeType='apk del'
        nginxConfigPath=/etc/nginx/http.d/
    elif { [[ -f "/etc/issue" ]] && grep -qi "debian" /etc/issue; } || { [[ -f "/proc/version" ]] && grep -qi "debian" /proc/version; } || { [[ -f "/etc/os-release" ]] && grep -qE '^ID="?debian"?$' /etc/os-release; }; then
        release="debian"
        installType='apt -y install'
        upgrade="apt update"
        updateReleaseInfoChange='apt-get --allow-releaseinfo-change update'
        removeType='apt -y autoremove'

    elif { [[ -f "/etc/issue" ]] && grep -qi "ubuntu" /etc/issue; } || { [[ -f "/proc/version" ]] && grep -qi "ubuntu" /proc/version; }; then
        release="ubuntu"
        installType='apt -y install'
        upgrade="apt update"
        updateReleaseInfoChange='apt-get --allow-releaseinfo-change update'
        removeType='apt -y autoremove'
        if grep </etc/issue -q -i "16."; then
            release=
        fi
    fi

    if [[ -z ${release} ]]; then
        echoContent red "\n本脚本不支持此系统，请将下方日志反馈给开发者\n"
        echoContent yellow "$(cat /etc/issue)"
        echoContent yellow "$(cat /proc/version)"
        exit 0
    fi
}

# 检查CPU提供商
checkCPUVendor() {
    if [[ -n $(which uname) ]]; then
        if [[ "$(uname)" == "Linux" ]]; then
            case "$(uname -m)" in
            'amd64' | 'x86_64')
                xrayCoreCPUVendor="Xray-linux-64"
                #                v2rayCoreCPUVendor="v2ray-linux-64"
                warpRegCoreCPUVendor="main-linux-amd64"
                singBoxCoreCPUVendor="-linux-amd64"
                ;;
            'armv8' | 'aarch64')
                cpuVendor="arm"
                xrayCoreCPUVendor="Xray-linux-arm64-v8a"
                #                v2rayCoreCPUVendor="v2ray-linux-arm64-v8a"
                warpRegCoreCPUVendor="main-linux-arm64"
                singBoxCoreCPUVendor="-linux-arm64"
                ;;
            *)
                echo "  不支持此CPU架构--->"
                exit 1
                ;;
            esac
        fi
    else
        echoContent red "  无法识别此CPU架构，默认amd64、x86_64--->"
        xrayCoreCPUVendor="Xray-linux-64"
        #        v2rayCoreCPUVendor="v2ray-linux-64"
    fi
}

# 初始化全局变量
initVar() {
    installType='yum -y install'
    removeType='yum -y remove'
    upgrade="yum -y update"
    echoType='echo -e'
    #    sudoCMD=""

    # 核心支持的cpu版本
    xrayCoreCPUVendor=""
    warpRegCoreCPUVendor=""
    cpuVendor=""

    # 域名
    domain=
    # 安装总进度
    totalProgress=1

    # 1.xray-core安装
    # 2.v2ray-core 安装
    # 3.v2ray-core[xtls] 安装
    coreInstallType=

    # 核心安装path
    # coreInstallPath=

    # v2ctl Path
    ctlPath=
    # 1.全部安装
    # 2.个性化安装
    # v2rayAgentInstallType=

    # 当前的个性化安装方式 01234
    currentInstallProtocolType=

    # 当前alpn的顺序
    currentAlpn=

    # 前置类型
    frontingType=

    # 选择的个性化安装方式
    selectCustomInstallType=

    # v2ray-core、xray-core配置文件的路径
    configPath=

    # xray-core reality状态
    realityStatus=

    # sing-box配置文件路径
    singBoxConfigPath=

    # sing-box端口

    singBoxVLESSVisionPort=
    singBoxVLESSRealityVisionPort=
    singBoxVLESSRealityGRPCPort=
    singBoxHysteria2Port=
    xrayHysteria2Port=
    singBoxTrojanPort=
    singBoxTuicPort=
    singBoxNaivePort=
    singBoxVMessWSPort=
    singBoxVLESSWSPort=
    singBoxVMessHTTPUpgradePort=

    # nginx订阅端口
    subscribePort=

    subscribeType=

    # sing-box reality serverName publicKey
    singBoxVLESSRealityGRPCServerName=
    singBoxVLESSRealityVisionServerName=
    singBoxVLESSRealityPublicKey=

    # xray-core reality serverName publicKey
    xrayVLESSRealityServerName=
    xrayVLESSRealityPort=
    xrayVLESSRealityVisionPort=
    xrayVLESSRealityXHTTPServerName=
    xrayVLESSRealityXHTTPort=
    xrayVLESSXHTTPTLSPort=
    xrayVLESSXHTTPTLSServerName=
    xHTTPTLSPort=
    #    xrayVLESSRealityPublicKey=

    #    interfaceName=
    # 端口跳跃

    hysteria2PortHoppingStart=
    hysteria2PortHoppingEnd=
    hysteria2PortHopping=

    #    tuicPortHoppingStart=
    #    tuicPortHoppingEnd=
    #    tuicPortHopping=

    # tuic配置文件路径
    #    tuicConfigPath=
    tuicAlgorithm=
    tuicPort=

    # 配置文件的path
    currentPath=

    # 配置文件的host
    currentHost=

    # 安装时选择的core类型
    selectCoreType=

    # 黄金抗封锁三件套预设标志
    goldenTrioPreset=false

    # 默认core版本
    #    v2rayCoreVersion=

    # 随机路径
    customPath=

    # centos version
    centosVersion=

    # UUID
    currentUUID=

    # clients
    currentClients=

    # previousClients
    #    previousClients=

    localIP=

    # 定时任务执行任务名称 RenewTLS-更新证书 UpdateGeo-更新geo文件
    cronName=$1

    # tls安装失败后尝试的次数
    installTLSCount=

    # BTPanel状态
    #	BTPanelStatus=
    # 宝塔域名
    btDomain=
    # nginx配置文件路径
    nginxConfigPath=/etc/nginx/conf.d/
    nginxStaticPath=/usr/share/nginx/html/

    # 是否为预览版
    prereleaseStatus=false

    # ssl类型
    sslType=
    # SSL CF API Token
    cfAPIToken=

    # ssl邮箱
    sslEmail=

    # 证书距离真实到期时间少于此天数时自动续期
    sslRenewalThresholdDays=7

    # dns ssl状态
    #    dnsSSLStatus=

    # dns tls domain
    dnsTLSDomain=
    ipType=

    # 该域名是否通过dns安装通配符证书
    #    installDNSACMEStatus=

    # 自定义端口
    customPort=

    # hysteria端口
    hysteriaPort=

    # hysteria协议
    #    hysteriaProtocol=

    # hysteria延迟
    #    hysteriaLag=

    # hysteria下行速度
    hysteria2ClientDownloadSpeed=

    # hysteria上行速度
    hysteria2ClientUploadSpeed=

    # Reality
    realityPrivateKey=
    realityServerName=
    realityDestDomain=

    # 端口状态
    #    isPortOpen=
    # 通配符域名状态
    #    wildcardDomainStatus=
    # 通过nginx检查的端口
    #    nginxIPort=

    # wget show progress
    wgetShowProgressStatus=

    # warp
    reservedWarpReg=
    publicKeyWarpReg=
    addressWarpReg=
    secretKeyWarpReg=

    # 上次安装配置状态
    lastInstallationConfig=

}

# Normalize Xray protocol selections while keeping Reality-only choices standalone.
normalizeXrayInstallSelection() {
    local input=${1:-}
    input=${input// /}
    local token
    local normalized=
    local has_zero=false
    local has_legacy=false
    IFS=',' read -ra selection <<<"${input}"
    for token in "${selection[@]}"; do
        [[ -z "${token}" ]] && continue
        case "${token}" in
        0) has_zero=true ;;
        1 | 2 | 3 | 4 | 5) has_legacy=true ;;
        6 | 7 | 12 | 14) ;;
        *)
            printf 'invalid\n' >&2
            return 1
            ;;
        esac
        normalized+="${token},"
    done
    if [[ "${has_legacy}" == true && "${has_zero}" == false ]]; then
        normalized="0,${normalized}"
    fi
    printf ',%s\n' "${normalized}"
}

xraySelectionNeedsNginx() {
    [[ "${1:-}" =~ ,(0|1|3|4|5), ]]
}

xraySelectionNeedsCustomPort() {
    # An empty selection is the full-install sentinel used by xrayCoreInstall.
    [[ -z "${1:-}" || "${1:-}" =~ ,(0|1|2|3|4|5), ]]
}

xraySelectionNeedsCertificate() {
    [[ "${1:-}" =~ ,(0|1|2|3|4|5|6|11|13|14), ]]
}

isValidXHTTPTLSPort() {
    [[ "${1:-}" =~ ^[0-9]+$ ]] && ((10#${1} >= 10000 && 10#${1} <= 30000))
}

buildXrayXHTTPTLSConfig() {
    local port=$1 domainName=$2 customPath=$3 clientsJson=$4
    jq -n --arg domain "${domainName}" --arg path "/${customPath#\/}xHTTP" \
        --argjson clients "${clientsJson}" --argjson publicPort "${port}" '
      {inbounds:[
        {listen:"127.0.0.1",port:45988,protocol:"vless",tag:"VLESSXHTTPTLS",
         settings:{clients:$clients,decryption:"none"},
         streamSettings:{network:"xhttp",security:"tls",
           tlsSettings:{serverName:$domain,minVersion:"1.2",rejectUnknownSni:true,
             certificates:[{certificateFile:("/etc/v2ray-agent/tls/"+$domain+".crt"),keyFile:("/etc/v2ray-agent/tls/"+$domain+".key")}]},
           xhttpSettings:{host:$domain,path:$path,mode:"auto"}}},
        {listen:"0.0.0.0",port:$publicPort,protocol:"dokodemo-door",tag:"dokodemo-in-VLESSXHTTPTLS",
         settings:{address:"127.0.0.1",port:45988,network:"tcp"},streamSettings:{network:"tcp",security:"none"}}
      ]}'
}

buildVLESSXHTTPTLSURI() {
    local address=$1 port=$2 uuidValue=$3 domainName=$4 pathValue=$5 modeValue=$6 name=$7
    pathValue="/${pathValue#\/}"
    local encodedName
    encodedName=$(jq -rn --arg s "${name}" '$s|@uri') || return 1
    printf 'vless://%s@%s:%s?encryption=none&security=tls&type=xhttp&sni=%s&host=%s&fp=chrome&alpn=h2&path=%%2F%s&mode=%s#%s\n' \
        "${uuidValue}" "${address}" "${port}" "${domainName}" "${domainName}" "${pathValue#/}" "${modeValue}" "${encodedName}"
}

buildMihomoXHTTPTLSNode() {
    local address=$1 port=$2 uuidValue=$3 domainName=$4 pathValue=$5 modeValue=$6 name=$7
    pathValue="/${pathValue#\/}"
    cat <<EOF
  - name: "${name}"
    type: vless
    server: ${address}
    port: ${port}
    uuid: ${uuidValue}
    udp: true
    tls: true
    network: xhttp
    packet-encoding: xudp
    client-fingerprint: chrome
    alpn: [h2]
    servername: ${domainName}
    xhttp-opts:
      path: ${pathValue}
      host: ${domainName}
      mode: ${modeValue}
EOF
}

uniqueCDNAddresses() {
    local csv=${1:-}
    local entry trimmed
    local seen=$'\n'
    IFS=',' read -ra entries <<<"${csv}"
    for entry in "${entries[@]}"; do
        trimmed=$(echo "${entry}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        [[ -z "${trimmed}" ]] && continue
        [[ "${seen}" == *$'\n'"${trimmed}"$'\n'* ]] && continue
        seen="${seen}${trimmed}"$'\n'
        printf '%s\n' "${trimmed}"
    done
}

listXHTTPTLSEndpoints() {
    local originAddress=$1 originPort=$2 cdnCsv=${3:-}
    printf '%s\t%s\tauto\n' "${originAddress}" "${originPort}"
    while IFS= read -r address; do
        [[ -n "${address}" ]] && printf '%s\t443\tpacket-up\n' "${address}"
    done < <(uniqueCDNAddresses "${cdnCsv}")
}

buildXHTTPTLSNodeName() {
    local accountName=$1 endpointIndex=${2:-0} usedNames=${3:-}
    local candidate base suffix=1
    if [[ "${endpointIndex}" == 0 ]]; then
        candidate=${accountName}
    else
        candidate="${accountName}_cdn${endpointIndex}"
    fi
    base=${candidate}
    while [[ "${usedNames}" == *$'\n'"${candidate}"$'\n'* ]]; do
        candidate="${base}_${suffix}"
        suffix=$((suffix + 1))
    done
    printf '%s\n' "${candidate}"
}

# 校验 UUID 格式（8-4-4-4-12 十六进制）
isValidUUID() {
    [[ "${1:-}" =~ ^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$ ]]
}

# 使用 jq 原子更新并校验 JSON 文件
jqUpdateJsonFile() {
    local targetFile=$1
    shift
    [[ -f "${targetFile}" ]] || return 1
    local tmpFile
    tmpFile=$(mktemp "${targetFile}.XXXXXX") || return 1
    if jq "$@" "${targetFile}" >"${tmpFile}" && jq -e . "${tmpFile}" >/dev/null 2>&1; then
        mv -f "${tmpFile}" "${targetFile}" || {
            rm -f "${tmpFile}"
            return 1
        }
        return 0
    fi
    rm -f "${tmpFile}"
    return 1
}

# 转义 sed 正则元字符与替换字符串特殊字符
escapeSedRegex() {
    printf '%s' "$1" | sed 's/[][\.^$*+?(){}|/\\]/\\&/g'
}

escapeSedReplacement() {
    printf '%s' "$1" | sed 's/[\\/&]/\\&/g'
}

# Restore every file if a multi-protocol user deletion fails.
restoreXrayUserConfigs() {
    local backupDir=$1 file index=0 status=0
    shift
    for file in "$@"; do
        cp -p "${backupDir}/${index}.backup" "${file}" || status=1
        index=$((index + 1))
    done
    return "${status}"
}

# Stage all changes before writing files and reloading the cores.
deleteXrayUserByUUID() {
    local uuidValue=$1 backupDir file tmpFile index=0 failed=false
    local -a files=()
    [[ -n "${uuidValue}" && -n "${configPath}" ]] || return 1
    backupDir=$(mktemp -d "${TMPDIR:-/tmp}/v2ray-agent-delete.XXXXXX") || return 1
    for file in "${configPath}"*_inbounds.json; do
        [[ -f "${file}" ]] && files+=("${file}")
    done
    if [[ -n "${singBoxConfigPath}" ]]; then
        for file in "${singBoxConfigPath}06_hysteria2_inbounds.json" "${singBoxConfigPath}09_tuic_inbounds.json"; do
            [[ -f "${file}" ]] && files+=("${file}")
        done
    fi
    for file in "${files[@]}"; do
        if ! cp -p "${file}" "${backupDir}/${index}.backup" ||
            ! jq -e --arg uuid "${uuidValue}" '
              .inbounds |= map(
                if (.settings.clients? | type) == "array" then
                  .settings.clients |= map(select((.id? != $uuid) and (.password? != $uuid)))
                elif (.settings.users? | type) == "array" then
                  .settings.users |= map(select(.auth? != $uuid))
                elif .type == "hysteria2" and (.users? | type) == "array" then
                  .users |= map(select(.password? != $uuid))
                elif .type == "tuic" and (.users? | type) == "array" then
                  .users |= map(select(.uuid? != $uuid))
                else . end)' "${file}" >"${backupDir}/${index}.json"; then
            rm -rf "${backupDir}"
            return 1
        fi
        index=$((index + 1))
    done
    for file in "${files[@]}"; do
        local userCore=xray
        [[ "$file" != "${singBoxConfigPath}"* || -z "${singBoxConfigPath}" ]] || userCore=sing-box
        socks5OutboundCheckUserRemoval "$userCore" "$file" uuid "$uuidValue" || {
            rm -rf "$backupDir"
            return 1
        }
    done
    index=0
    for file in "${files[@]}"; do
        if ! cmp -s "${backupDir}/${index}.backup" "${backupDir}/${index}.json"; then
            tmpFile=$(mktemp "${file}.delete.XXXXXX") || {
                failed=true
                break
            }
            if ! cp -p "${file}" "${tmpFile}" ||
                ! cat "${backupDir}/${index}.json" >"${tmpFile}" ||
                ! mv -f "${tmpFile}" "${file}"; then
                rm -f "${tmpFile}"
                failed=true
                break
            fi
        fi
        index=$((index + 1))
    done
    if [[ "${failed}" == false ]] && ! "${ctlPath}" run -test -confdir "${configPath}"; then
        failed=true
    fi
    if [[ "${failed}" == false && -n "${singBoxConfigPath}" ]]; then
        local singBoxCtl="${singBoxConfigPath%/conf/config/}/sing-box"
        if ! "${singBoxCtl}" merge "${backupDir}/sing-box.json" -C "${singBoxConfigPath}" -D "${singBoxConfigPath%config/}" ||
            ! "${singBoxCtl}" check -c "${backupDir}/sing-box.json" -D "${singBoxConfigPath%config/}"; then
            failed=true
        fi
    fi
    if [[ "${failed}" == true ]]; then
        if restoreXrayUserConfigs "${backupDir}" "${files[@]}"; then
            rm -rf "${backupDir}"
        else
            echoContent red " ---> 恢复配置失败，备份保留在： ${backupDir}"
        fi
        return 1
    fi
    if ! reloadCore transaction; then
        if restoreXrayUserConfigs "${backupDir}" "${files[@]}" && reloadCore transaction; then
            rm -rf "${backupDir}"
        else
            echoContent red " ---> 恢复服务失败，备份保留在： ${backupDir}"
        fi
        return 1
    fi
    rm -rf "${backupDir}"
}

getXrayAccountReferenceConfig() {
    local candidate
    for candidate in \
        "${configPath}${frontingType:-}.json" \
        "${configPath}${frontingTypeReality:-}.json" \
        "${configPath}14_VLESS_XHTTP_TLS_inbounds.json" \
        "${configPath}12_VLESS_XHTTP_inbounds.json" \
        "${configPath}06_hysteria2_inbounds.json"; do
        if [[ -f "${candidate}" ]] && jq -e '(.inbounds[0].settings.clients // .inbounds[1].settings.clients // .inbounds[0].settings.users) | type == "array"' "${candidate}" >/dev/null 2>&1; then
            printf '%s\n' "${candidate}"
            return 0
        fi
    done
    return 1
}

# 读取tls证书详情
readAcmeTLS() {
    local readAcmeDomain=
    installedDNSAPIStatus=
    if [[ -n "${currentHost}" ]]; then
        readAcmeDomain="${currentHost}"
    fi

    if [[ -n "${domain}" ]]; then
        readAcmeDomain="${domain}"
    fi

    dnsTLSDomain=$(echo "${readAcmeDomain}" | awk -F "." '{$1="";print $0}' | sed 's/^[[:space:]]*//' | sed 's/ /./g')
    if [[ -s "$HOME/.acme.sh/${readAcmeDomain}_ecc/${readAcmeDomain}.key" && -s "$HOME/.acme.sh/${readAcmeDomain}_ecc/${readAcmeDomain}.cer" ]]; then
        return 0
    fi
    if compgen -G "$HOME/.acme.sh/*${dnsTLSDomain}_ecc/*${dnsTLSDomain}.key" >/dev/null 2>&1 && compgen -G "$HOME/.acme.sh/*${dnsTLSDomain}_ecc/*${dnsTLSDomain}.cer" >/dev/null 2>&1; then
        installedDNSAPIStatus=true
    fi
}

# 读取默认自定义端口
readCustomPort() {
    if [[ -n "${configPath}" && -n "${frontingType}" && -z "${realityStatus}" && "${coreInstallType}" == "1" ]] &&
        [[ -f "${configPath}${frontingType}.json" ]]; then
        local port=
        port=$(jq -r .inbounds[0].port "${configPath}${frontingType}.json")
        if [[ "${port}" != "443" ]]; then
            customPort=${port}
        fi
    fi
}

# 读取nginx订阅端口
readNginxSubscribe() {
    subscribePort=
    subscribeType=https
    subscribeDomain=
    local subscribeConfig="${nginxConfigPath}subscribe.conf"
    [[ -f "${subscribeConfig}" ]] || return 0
    grep -q "sing-box" "${subscribeConfig}" || return 0
    subscribePort=$(awk 'BEGIN { RS=";" } { gsub(/#[^\n]*/, ""); for (i=1; i<NF; i++) if ($i == "listen") {
        port=$(i+1); sub(/^.*:/, "", port);
        if (port ~ /^[0-9]+$/ && !seen[port]++) {
            order[++cnt] = port
        }
    }} END {
        if (cnt > 1) {
            printf "\033[31m ---> [警告] 订阅 Nginx 配置存在不一致的 listen 端口: " > "/dev/stderr"
            for (j=1; j<=cnt; j++) printf "%s%s", (j>1?", ":""), order[j] > "/dev/stderr"
            printf "，建议通过端口管理重新同步\033[0m\n" > "/dev/stderr"
        }
        if (cnt > 0) print order[1]
    }' "${subscribeConfig}")
    subscribeDomain=$(awk 'BEGIN { RS=";" } { for (i=1; i<NF; i++) if ($i == "server_name") { print $(i+1); exit }}' "${subscribeConfig}")
    if [[ -n "${currentHost}" && -n "${subscribeDomain}" && "${subscribeDomain}" != "${currentHost}" ]]; then
        subscribePort=
        subscribeType=
    elif ! grep -Eq '(^|[;[:space:]])listen[^;]*[[:space:]]ssl([;[:space:]]|$)' "${subscribeConfig}"; then
        subscribeType=http
    fi
}

# 检测安装方式
readInstallType() {
    coreInstallType=
    configPath=
    singBoxConfigPath=

    # 1.检测安装目录
    if [[ -d "/etc/v2ray-agent" ]]; then
        if [[ -f "/etc/v2ray-agent/xray/xray" ]]; then
            # 检测xray-core
            if [[ -d "/etc/v2ray-agent/xray/conf" ]] && [[ -f "/etc/v2ray-agent/xray/conf/02_VLESS_TCP_inbounds.json" || -f "/etc/v2ray-agent/xray/conf/02_trojan_TCP_inbounds.json" || -f "/etc/v2ray-agent/xray/conf/06_hysteria2_inbounds.json" || -f "/etc/v2ray-agent/xray/conf/07_VLESS_vision_reality_inbounds.json" || -f "/etc/v2ray-agent/xray/conf/12_VLESS_XHTTP_inbounds.json" || -f "/etc/v2ray-agent/xray/conf/14_VLESS_XHTTP_TLS_inbounds.json" ]]; then
                # xray-core
                configPath=/etc/v2ray-agent/xray/conf/
                ctlPath=/etc/v2ray-agent/xray/xray
                coreInstallType=1

                if [[ -f "${configPath}07_VLESS_vision_reality_inbounds.json" ]]; then
                    realityStatus=7
                fi
                if [[ -f "${configPath}12_VLESS_XHTTP_inbounds.json" ]]; then
                    realityStatus=12
                fi
                if [[ -f "${configPath}14_VLESS_XHTTP_TLS_inbounds.json" ]]; then
                    realityStatus=14
                fi
                if [[ -f "/etc/v2ray-agent/sing-box/sing-box" ]] && [[ -f "/etc/v2ray-agent/sing-box/conf/config/06_hysteria2_inbounds.json" || -f "/etc/v2ray-agent/sing-box/conf/config/09_tuic_inbounds.json" || -f "/etc/v2ray-agent/sing-box/conf/config/20_socks5_inbounds.json" ]]; then
                    singBoxConfigPath=/etc/v2ray-agent/sing-box/conf/config/
                fi
            fi
        fi
        if [[ -z "${coreInstallType}" && -x "/etc/v2ray-agent/sing-box/sing-box" && -f "/etc/v2ray-agent/sing-box/conf/config.json" ]] &&
            jq -e '[.inbounds[]?]|length>0' /etc/v2ray-agent/sing-box/conf/config.json >/dev/null 2>&1; then
            # 检测sing-box
            ctlPath=/etc/v2ray-agent/sing-box/sing-box
            coreInstallType=2
            configPath=/etc/v2ray-agent/sing-box/conf/config/
            singBoxConfigPath=/etc/v2ray-agent/sing-box/conf/config/
        fi
    fi
}

# 读取协议类型
readInstallProtocolType() {
    currentInstallProtocolType=
    frontingType=

    xrayVLESSRealityPort=
    xrayVLESSRealityVisionPort=
    xrayVLESSRealityServerName=
    xrayHysteria2Port=

    xrayVLESSRealityXHTTPort=
    xrayVLESSRealityXHTTPServerName=
    xrayVLESSXHTTPTLSServerName=

    #    currentRealityXHTTPPrivateKey=
    currentRealityXHTTPPublicKey=

    currentRealityPrivateKey=
    currentRealityPublicKey=

    currentRealityMldsa65Seed=
    currentRealityMldsa65Verify=

    singBoxVLESSVisionPort=
    singBoxHysteria2Port=
    singBoxTrojanPort=

    frontingTypeReality=
    singBoxVLESSRealityVisionPort=
    singBoxVLESSRealityVisionServerName=
    singBoxVLESSRealityGRPCPort=
    singBoxVLESSRealityGRPCServerName=
    singBoxAnyTLSPort=
    singBoxTuicPort=
    singBoxNaivePort=
    singBoxVLESSWSPort=
    singBoxVMessWSPort=
    singBoxVMessHTTPUpgradePort=
    singBoxSocks5Port=
    xrayVLESSXHTTPTLSPort=

    [[ -n "${configPath}" && -d "${configPath}" ]] || return 0

    while read -r row; do
        if echo "${row}" | grep -q VLESS_TCP_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}0,"
            frontingType=02_VLESS_TCP_inbounds
            if [[ "${coreInstallType}" == "2" ]]; then
                singBoxVLESSVisionPort=$(jq .inbounds[0].listen_port "${row}.json")
            fi
        fi
        if echo "${row}" | grep -q VLESS_WS_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}1,"
            if [[ "${coreInstallType}" == "2" ]]; then
                frontingType=03_VLESS_WS_inbounds
                singBoxVLESSWSPort=$(jq .inbounds[0].listen_port "${row}.json")
            fi
        fi
        if echo "${row}" | grep -q VLESS_XHTTP_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}12,"
            xrayVLESSRealityXHTTPort=$(jq -r .inbounds[0].port "${row}.json")

            xrayVLESSRealityXHTTPServerName=$(jq -r .inbounds[0].streamSettings.realitySettings.serverNames[0] "${row}.json")

            currentRealityXHTTPPublicKey=$(jq -r .inbounds[0].streamSettings.realitySettings.publicKey "${row}.json")
            currentRealityMldsa65Seed=$(jq -r '.inbounds[0].streamSettings.realitySettings.mldsa65Seed // empty' "${row}.json")
            currentRealityMldsa65Verify=$(jq -r '.inbounds[0].streamSettings.realitySettings.mldsa65Verify // empty' "${row}.json")
            #            currentRealityXHTTPPrivateKey=$(jq -r .inbounds[0].streamSettings.realitySettings.privateKey "${row}.json")

            #            if [[ "${coreInstallType}" == "2" ]]; then
            #                frontingType=03_VLESS_WS_inbounds
            #                singBoxVLESSWSPort=$(jq .inbounds[0].listen_port "${row}.json")
            #            fi
        fi

        if echo "${row}" | grep -q 14_VLESS_XHTTP_TLS_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}14,"
            xrayVLESSXHTTPTLSPort=$(jq -r '.inbounds[1].port' "${row}.json")
            xrayVLESSXHTTPTLSServerName=$(jq -r '.inbounds[0].streamSettings.tlsSettings.serverName' "${row}.json")
            [[ -z "${xrayVLESSXHTTPTLSServerName}" || "${xrayVLESSXHTTPTLSServerName}" == null ]] && xrayVLESSXHTTPTLSServerName=$(jq -r '.inbounds[0].streamSettings.xhttpSettings.host' "${row}.json")
        fi

        if echo "${row}" | grep -q trojan_gRPC_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}2,"
        fi
        if echo "${row}" | grep -q VMess_WS_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}3,"
            if [[ "${coreInstallType}" == "2" ]]; then
                frontingType=05_VMess_WS_inbounds
                singBoxVMessWSPort=$(jq .inbounds[0].listen_port "${row}.json")
            fi
        fi
        if echo "${row}" | grep -q trojan_TCP_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}4,"
            if [[ "${coreInstallType}" == "2" ]]; then
                frontingType=04_trojan_TCP_inbounds
                singBoxTrojanPort=$(jq .inbounds[0].listen_port "${row}.json")
            fi
        fi
        if echo "${row}" | grep -q VLESS_gRPC_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}5,"
        fi
        if echo "${row}" | grep -q hysteria2_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}6,"
            if [[ "${coreInstallType}" == "1" ]]; then
                xrayHysteria2Port=$(jq -r '.inbounds[0].port' "${row}.json")
            elif [[ "${coreInstallType}" == "2" ]]; then
                frontingType=06_hysteria2_inbounds
                singBoxHysteria2Port=$(jq .inbounds[0].listen_port "${row}.json")
            fi
        fi
        if echo "${row}" | grep -q VLESS_vision_reality_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}7,"
            if [[ "${coreInstallType}" == "1" ]]; then
                xrayVLESSRealityServerName=$(jq -r .inbounds[1].streamSettings.realitySettings.serverNames[0] "${row}.json")
                realityServerName=${xrayVLESSRealityServerName}
                xrayVLESSRealityPort=$(jq -r .inbounds[0].port "${row}.json")

                realityDomainPort=$(jq -r .inbounds[1].streamSettings.realitySettings.target "${row}.json" | awk -F '[:]' '{print $2}')

                currentRealityPublicKey=$(jq -r .inbounds[1].streamSettings.realitySettings.publicKey "${row}.json")
                currentRealityPrivateKey=$(jq -r .inbounds[1].streamSettings.realitySettings.privateKey "${row}.json")

                currentRealityMldsa65Seed=$(jq -r '.inbounds[1].streamSettings.realitySettings.mldsa65Seed // empty' "${row}.json")
                currentRealityMldsa65Verify=$(jq -r '.inbounds[1].streamSettings.realitySettings.mldsa65Verify // empty' "${row}.json")

                frontingTypeReality=07_VLESS_vision_reality_inbounds

            elif [[ "${coreInstallType}" == "2" ]]; then
                frontingTypeReality=07_VLESS_vision_reality_inbounds
                singBoxVLESSRealityVisionPort=$(jq -r .inbounds[0].listen_port "${row}.json")
                singBoxVLESSRealityVisionServerName=$(jq -r .inbounds[0].tls.server_name "${row}.json")
                realityDomainPort=$(jq -r .inbounds[0].tls.reality.handshake.server_port "${row}.json")

                realityServerName=${singBoxVLESSRealityVisionServerName}
                if [[ -f "${configPath}reality_key" ]]; then
                    singBoxVLESSRealityPublicKey=$(grep "publicKey" <"${configPath}reality_key" | awk -F "[:]" '{print $2}')

                    currentRealityPrivateKey=$(jq -r .inbounds[0].tls.reality.private_key "${row}.json")
                    currentRealityPublicKey=$(grep "publicKey" <"${configPath}reality_key" | awk -F "[:]" '{print $2}')
                fi
            fi
        fi
        if echo "${row}" | grep -q VLESS_vision_gRPC_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}8,"
            if [[ "${coreInstallType}" == "2" ]]; then
                frontingTypeReality=08_VLESS_vision_gRPC_inbounds
                singBoxVLESSRealityGRPCPort=$(jq -r .inbounds[0].listen_port "${row}.json")
                singBoxVLESSRealityGRPCServerName=$(jq -r .inbounds[0].tls.server_name "${row}.json")
                if [[ -f "${configPath}reality_key" ]]; then
                    singBoxVLESSRealityPublicKey=$(grep "publicKey" <"${configPath}reality_key" | awk -F "[:]" '{print $2}')
                fi
            fi
        fi
        if echo "${row}" | grep -q tuic_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}9,"
            if [[ "${coreInstallType}" == "2" ]]; then
                frontingType=09_tuic_inbounds
                singBoxTuicPort=$(jq .inbounds[0].listen_port "${row}.json")
            fi
        fi
        if echo "${row}" | grep -q naive_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}10,"
            if [[ "${coreInstallType}" == "2" ]]; then
                frontingType=10_naive_inbounds
                singBoxNaivePort=$(jq .inbounds[0].listen_port "${row}.json")
            fi
        fi
        if echo "${row}" | grep -q anytls_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}13,"
            if [[ "${coreInstallType}" == "2" ]]; then
                frontingType=13_anytls_inbounds
                singBoxAnyTLSPort=$(jq .inbounds[0].listen_port "${row}.json")
            fi
        fi
        if echo "${row}" | grep -q VMess_HTTPUpgrade_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}11,"
            if [[ "${coreInstallType}" == "2" ]]; then
                frontingType=11_VMess_HTTPUpgrade_inbounds
                singBoxVMessHTTPUpgradePort=$(grep 'listen' "${nginxConfigPath}sing_box_VMess_HTTPUpgrade.conf" 2>/dev/null | awk '{print $2}')
            fi
        fi
        if echo "${row}" | grep -q socks5_inbounds; then
            currentInstallProtocolType="${currentInstallProtocolType}20,"
            singBoxSocks5Port=$(jq .inbounds[0].listen_port "${row}.json")
        fi

    done < <(find "${configPath}" -name "*inbounds.json" | sort | awk -F "[.]" '{print $1}')

    if [[ "${coreInstallType}" == "1" && -n "${singBoxConfigPath}" ]]; then
        if [[ -f "${singBoxConfigPath}06_hysteria2_inbounds.json" ]]; then
            currentInstallProtocolType="${currentInstallProtocolType}6,"
            singBoxHysteria2Port=$(jq .inbounds[0].listen_port "${singBoxConfigPath}06_hysteria2_inbounds.json")
        fi
        if [[ -f "${singBoxConfigPath}09_tuic_inbounds.json" ]]; then
            currentInstallProtocolType="${currentInstallProtocolType}9,"
            singBoxTuicPort=$(jq .inbounds[0].listen_port "${singBoxConfigPath}09_tuic_inbounds.json")
        fi
    fi
    if [[ "${coreInstallType}" == "1" && -f "${singBoxConfigPath}20_socks5_inbounds.json" ]]; then
        currentInstallProtocolType="${currentInstallProtocolType}20,"
        singBoxSocks5Port=$(jq -r '.inbounds[0].listen_port' "${singBoxConfigPath}20_socks5_inbounds.json")
    fi
    if [[ -n "${currentInstallProtocolType}" && "${currentInstallProtocolType:0:1}" != "," ]]; then
        currentInstallProtocolType=",${currentInstallProtocolType}"
    fi
}

# 检查是否安装宝塔
checkBTPanel() {
    if [[ -n $(pgrep -f "BT-Panel") ]]; then
        # 读取域名
        if [[ -d '/www/server/panel/vhost/cert/' && -n $(find /www/server/panel/vhost/cert/*/fullchain.pem) ]]; then
            if [[ -z "${currentHost}" ]]; then
                echoContent skyBlue "\n读取宝塔配置\n"

                find /www/server/panel/vhost/cert/*/fullchain.pem | awk -F "[/]" '{print $7}' | awk '{print NR""":"$0}'

                read -r -p "请输入编号选择:" selectBTDomain
            else
                selectBTDomain=$(find /www/server/panel/vhost/cert/*/fullchain.pem | awk -F "[/]" '{print $7}' | awk '{print NR""":"$0}' | grep "${currentHost}" | cut -d ":" -f 1)
            fi

            if [[ -n "${selectBTDomain}" ]]; then
                btDomain=$(find /www/server/panel/vhost/cert/*/fullchain.pem | awk -F "[/]" '{print $7}' | awk '{print NR""":"$0}' | grep -e "^${selectBTDomain}:" | cut -d ":" -f 2)

                if [[ -z "${btDomain}" ]]; then
                    echoContent red " ---> 选择错误，请重新选择"
                    checkBTPanel
                else
                    domain=${btDomain}
                    if [[ ! -f "/etc/v2ray-agent/tls/${btDomain}.crt" && ! -f "/etc/v2ray-agent/tls/${btDomain}.key" ]]; then
                        ln -s "/www/server/panel/vhost/cert/${btDomain}/fullchain.pem" "/etc/v2ray-agent/tls/${btDomain}.crt"
                        ln -s "/www/server/panel/vhost/cert/${btDomain}/privkey.pem" "/etc/v2ray-agent/tls/${btDomain}.key"
                    fi

                    nginxStaticPath="/www/wwwroot/${btDomain}/html/"

                    mkdir -p "/www/wwwroot/${btDomain}/html/"

                    if [[ -f "/www/wwwroot/${btDomain}/.user.ini" ]]; then
                        chattr -i "/www/wwwroot/${btDomain}/.user.ini"
                    fi
                    nginxConfigPath="/www/server/panel/vhost/nginx/"
                fi
            else
                echoContent red " ---> 选择错误，请重新选择"
                checkBTPanel
            fi
        fi
    fi
}
check1Panel() {
    if [[ -n $(pgrep -f "1panel") ]]; then
        # 读取域名
        if [[ -d '/opt/1panel/apps/openresty/openresty/www/sites/' && -n $(find /opt/1panel/apps/openresty/openresty/www/sites/*/ssl/fullchain.pem) ]]; then
            if [[ -z "${currentHost}" ]]; then
                echoContent skyBlue "\n读取1Panel配置\n"

                find /opt/1panel/apps/openresty/openresty/www/sites/*/ssl/fullchain.pem | awk -F "[/]" '{print $9}' | awk '{print NR""":"$0}'

                read -r -p "请输入编号选择:" selectBTDomain
            else
                selectBTDomain=$(find /opt/1panel/apps/openresty/openresty/www/sites/*/ssl/fullchain.pem | awk -F "[/]" '{print $9}' | awk '{print NR""":"$0}' | grep "${currentHost}" | cut -d ":" -f 1)
            fi

            if [[ -n "${selectBTDomain}" ]]; then
                btDomain=$(find /opt/1panel/apps/openresty/openresty/www/sites/*/ssl/fullchain.pem | awk -F "[/]" '{print $9}' | awk '{print NR""":"$0}' | grep "${selectBTDomain}:" | cut -d ":" -f 2)

                if [[ -z "${btDomain}" ]]; then
                    echoContent red " ---> 选择错误，请重新选择"
                    check1Panel
                else
                    domain=${btDomain}
                    if [[ ! -f "/etc/v2ray-agent/tls/${btDomain}.crt" && ! -f "/etc/v2ray-agent/tls/${btDomain}.key" ]]; then
                        ln -s "/opt/1panel/apps/openresty/openresty/www/sites/${btDomain}/ssl/fullchain.pem" "/etc/v2ray-agent/tls/${btDomain}.crt"
                        ln -s "/opt/1panel/apps/openresty/openresty/www/sites/${btDomain}/ssl/privkey.pem" "/etc/v2ray-agent/tls/${btDomain}.key"
                    fi

                    nginxStaticPath="/opt/1panel/apps/openresty/openresty/www/sites/${btDomain}/index/"
                fi
            else
                echoContent red " ---> 选择错误，请重新选择"
                check1Panel
            fi
        fi
    fi
}

# 检查防火墙
allowPort() {
    local type=$2
    if [[ -z "${type}" ]]; then
        type=tcp
    fi
    # 如果防火墙启动状态则添加相应的开放端口
    if command -v dpkg >/dev/null 2>&1 && dpkg -l | grep -q "^[[:space:]]*ii[[:space:]]\+ufw"; then
        if ufw status | grep -q "Status: active"; then
            if ! ufw status | grep -q "$1/${type}"; then
                sudo ufw allow "$1/${type}" || return 1
                checkUFWAllowPort "$1" || return 1
            fi
        fi
    elif systemctl status firewalld 2>/dev/null | grep -q "active (running)"; then
        local updateFirewalldStatus=
        if ! firewall-cmd --list-ports --permanent | grep -qw "$1/${type}"; then
            updateFirewalldStatus=true
            local firewallPort=$1
            if echo "${firewallPort}" | grep -q ":"; then
                firewallPort=$(echo "${firewallPort}" | awk -F ":" '{print $1"-"$2}')
            fi
            firewall-cmd --zone=public --add-port="${firewallPort}/${type}" --permanent || return 1
            checkFirewalldAllowPort "${firewallPort}" || return 1
        fi

        if echo "${updateFirewalldStatus}" | grep -q "true"; then
            firewall-cmd --reload || return 1
        fi
    elif rc-update show 2>/dev/null | grep -q ufw; then
        if ufw status | grep -q "Status: active"; then
            if ! ufw status | grep -q "$1/${type}"; then
                sudo ufw allow "$1/${type}" || return 1
                checkUFWAllowPort "$1" || return 1
            fi
        fi
    elif command -v dpkg >/dev/null 2>&1 && dpkg -l | grep -q "^[[:space:]]*ii[[:space:]]\+netfilter-persistent" && systemctl status netfilter-persistent 2>/dev/null | grep -q "active (exited)"; then
        local updateFirewalldStatus=
        if ! iptables -L | grep -q "$1/${type}(mack-a)"; then
            updateFirewalldStatus=true
            iptables -I INPUT -p "${type}" --dport "$1" -m comment --comment "allow $1/${type}(mack-a)" -j ACCEPT || return 1
        fi

        if echo "${updateFirewalldStatus}" | grep -q "true"; then
            netfilter-persistent save || return 1
        fi
    fi
}
# 获取公网IP
getPublicIP() {
    local type=4
    if [[ -n "$1" ]]; then
        type=$1
    fi
    if [[ -n "${currentHost}" && -z "$1" ]] && [[ "${singBoxVLESSRealityVisionServerName}" == "${currentHost}" || "${singBoxVLESSRealityGRPCServerName}" == "${currentHost}" || "${xrayVLESSRealityServerName}" == "${currentHost}" ]]; then
        echo "${currentHost}"
    else
        local currentIP=
        currentIP=$(curl -s "-${type}" http://www.cloudflare.com/cdn-cgi/trace | grep "ip" | awk -F "[=]" '{print $2}')
        if [[ -z "${currentIP}" && -z "$1" ]]; then
            currentIP=$(curl -s "-6" http://www.cloudflare.com/cdn-cgi/trace | grep "ip" | awk -F "[=]" '{print $2}')
        fi
        echo "${currentIP}"
    fi

}

# 输出ufw端口开放状态
checkUFWAllowPort() {
    if ufw status | grep -q "$1"; then
        echoContent green " ---> $1端口开放成功"
    else
        echoContent red " ---> $1端口开放失败"
        return 1
    fi
}

# 输出firewall-cmd端口开放状态
checkFirewalldAllowPort() {
    if firewall-cmd --list-ports --permanent | grep -q "$1"; then
        echoContent green " ---> $1端口开放成功"
    else
        echoContent red " ---> $1端口开放失败"
        return 1
    fi
}

# Return 0 when bandwidth is a positive numeric value; return 1 for 0/empty/invalid.
isHysteria2SpeedSet() {
    local val="${1:-0}"
    [[ "${val}" =~ ^[0-9]+([.][0-9]+)?$ ]] && [[ -n "${val//[0.]/}" ]]
}

# Format Hysteria2 bandwidth summary label for interactive menus.
formatHysteria2SpeedLabel() {
    local down="${1:-0}" up="${2:-0}"
    if ! isHysteria2SpeedSet "${down}" && ! isHysteria2SpeedSet "${up}"; then
        printf '不限速 (纯 BBR 自适应)'
    else
        local downText upText
        downText=$(isHysteria2SpeedSet "${down}" && echo "${down} Mbps" || echo "不限速(BBR)")
        upText=$(isHysteria2SpeedSet "${up}" && echo "${up} Mbps" || echo "不限速(BBR)")
        printf '下行 %s / 上行 %s (Brutal)' "${downText}" "${upText}"
    fi
}

# Synchronize Xray Hysteria2 inbound finalmask.quicParams safely with config test fallback.
syncXrayHysteria2InboundBandwidth() {
    local downSpeed=${1:-0} upSpeed=${2:-0} runTest=${3:-test}
    local xrayHy2File="${configPath:-/etc/v2ray-agent/xray/conf/}06_hysteria2_inbounds.json"
    [[ -f "${xrayHy2File}" ]] || return 0
    local tmpFile backupFile testDir
    tmpFile=$(mktemp "${xrayHy2File}.tmp.XXXXXX") || return 1
    backupFile=$(mktemp "${xrayHy2File}.bak.XXXXXX") || {
        rm -f "${tmpFile}"
        return 1
    }
    cp -p "${xrayHy2File}" "${backupFile}" || {
        rm -f "${tmpFile}" "${backupFile}"
        return 1
    }

    if ! jq --arg down "${downSpeed}" --arg up "${upSpeed}" '
        .inbounds[0].streamSettings |= (
            if (($down | tonumber) > 0 or ($up | tonumber) > 0) then
                .finalmask = ((.finalmask // {}) + {
                    "quicParams": (
                        ((.finalmask.quicParams // {}) | del(.brutalUp, .brutalDown)) +
                        (if ($down | tonumber) > 0 then {"brutalUp": ($down + " mbps")} else {} end) +
                        (if ($up | tonumber) > 0 then {"brutalDown": ($up + " mbps")} else {} end)
                    )
                })
            else
                if (.finalmask? | type) == "object" then
                    (.finalmask |= (
                        if (.quicParams? | type) == "object" then
                            (.quicParams |= del(.brutalUp, .brutalDown)) |
                            if (.quicParams | length) == 0 then del(.quicParams) else . end
                        else . end
                    )) |
                    if (.finalmask | length) == 0 then del(.finalmask) else . end
                else . end
            end
        )' "${xrayHy2File}" >"${tmpFile}"; then
        rm -f "${tmpFile}" "${backupFile}"
        return 1
    fi

    local xrayBin=/etc/v2ray-agent/xray/xray
    if [[ "${runTest}" != "no_test" && -x "${xrayBin}" ]] && { isHysteria2SpeedSet "${downSpeed}" || isHysteria2SpeedSet "${upSpeed}"; }; then
        testDir=$(mktemp -d "${TMPDIR:-/tmp}/v2ray-agent-hy2test.XXXXXX") || {
            rm -f "${tmpFile}" "${backupFile}"
            return 1
        }
        if jq -n --slurpfile inb "${tmpFile}" '{log:{loglevel:"none"},inbounds:$inb[0].inbounds,outbounds:[{protocol:"freedom"}]}' >"${testDir}/test.json" 2>/dev/null; then
            if ! "${xrayBin}" run -test -c "${testDir}/test.json" >/dev/null 2>&1; then
                rm -rf "${testDir}" "${tmpFile}" "${backupFile}"
                syncXrayHysteria2InboundBandwidth 0 0 no_test >/dev/null 2>&1 || true
                return 2
            fi
        fi
        rm -rf "${testDir}"
    fi

    if ! mv -f "${tmpFile}" "${xrayHy2File}"; then
        cp -p "${backupFile}" "${xrayHy2File}" >/dev/null 2>&1
        rm -f "${tmpFile}" "${backupFile}"
        return 1
    fi
    rm -f "${backupFile}"
    return 0
}

# Synchronize sing-box Hysteria2 inbound up_mbps/down_mbps safely (0 omits field for BBR).
syncSingBoxHysteria2InboundBandwidth() {
    local configFile=$1 downSpeed=${2:-0} upSpeed=${3:-0} runTest=${4:-test}
    [[ -f "${configFile}" ]] || return 0
    [[ "${downSpeed}" =~ ^[0-9]+([.][0-9]+)?$ ]] || downSpeed=0
    [[ "${upSpeed}" =~ ^[0-9]+([.][0-9]+)?$ ]] || upSpeed=0
    downSpeed=$((10#${downSpeed%%.*}))
    upSpeed=$((10#${upSpeed%%.*}))
    local tmpFile backupFile
    tmpFile=$(mktemp "${configFile}.tmp.XXXXXX") || return 1
    backupFile=$(mktemp "${configFile}.bak.XXXXXX") || {
        rm -f "${tmpFile}"
        return 1
    }
    cp -p "${configFile}" "${backupFile}" || {
        rm -f "${tmpFile}" "${backupFile}"
        return 1
    }

    if ! jq --argjson down "${downSpeed:-0}" --argjson up "${upSpeed:-0}" '
        .inbounds[0] |= (
            (if $down > 0 then .up_mbps = $down else del(.up_mbps) end) |
            (if $up > 0 then .down_mbps = $up else del(.down_mbps) end)
        )' "${configFile}" >"${tmpFile}"; then
        rm -f "${tmpFile}" "${backupFile}"
        return 1
    fi

    if ! mv -f "${tmpFile}" "${configFile}"; then
        cp -p "${backupFile}" "${configFile}" >/dev/null 2>&1
        rm -f "${tmpFile}" "${backupFile}"
        return 1
    fi

    local sbBin="${singBoxConfigPath%/conf/config/}/sing-box"
    if [[ "${runTest}" != "no_test" && -n "${singBoxConfigPath}" && -x "${sbBin}" && "${configFile}" == "${singBoxConfigPath}"* ]]; then
        local tmpCheckDir
        tmpCheckDir=$(mktemp -d "${TMPDIR:-/tmp}/v2ray-agent-sbcheck.XXXXXX") || tmpCheckDir=""
        if [[ -n "${tmpCheckDir}" ]]; then
            if ! "${sbBin}" merge "${tmpCheckDir}/sing-box.json" -C "${singBoxConfigPath}" -D "${singBoxConfigPath%config/}" >/dev/null 2>&1 ||
               ! "${sbBin}" check -c "${tmpCheckDir}/sing-box.json" -D "${singBoxConfigPath%config/}" >/dev/null 2>&1; then
                cp -p "${backupFile}" "${configFile}" >/dev/null 2>&1
                rm -rf "${tmpCheckDir}" "${backupFile}"
                return 2
            fi
            rm -rf "${tmpCheckDir}"
        fi
    fi
    rm -f "${backupFile}"
    return 0
}

# Xray client bandwidth hints stay outside the core configuration directory.
readXrayHysteria2Network() {
    local networkFile=/etc/v2ray-agent/xray/hysteria2_network.json
    hysteria2ClientUploadSpeed=50
    hysteria2ClientDownloadSpeed=100
    [[ -f "${networkFile}" ]] || return 0
    hysteria2ClientUploadSpeed=$(jq -r 'if .upload_mbps == null then 50 else .upload_mbps end' "${networkFile}") || return 1
    hysteria2ClientDownloadSpeed=$(jq -r 'if .download_mbps == null then 100 else .download_mbps end' "${networkFile}") || return 1
    [[ "${hysteria2ClientUploadSpeed}" =~ ^[0-9]+([.][0-9]+)?$ ]] || hysteria2ClientUploadSpeed=50
    [[ "${hysteria2ClientDownloadSpeed}" =~ ^[0-9]+([.][0-9]+)?$ ]] || hysteria2ClientDownloadSpeed=100
}

saveXrayHysteria2Network() {
    local networkFile=/etc/v2ray-agent/xray/hysteria2_network.json
    [[ "${hysteria2ClientUploadSpeed}" =~ ^[0-9]+([.][0-9]+)?$ ]] || hysteria2ClientUploadSpeed=50
    [[ "${hysteria2ClientDownloadSpeed}" =~ ^[0-9]+([.][0-9]+)?$ ]] || hysteria2ClientDownloadSpeed=100
    mkdir -p "${networkFile%/*}" || return 1
    jq -n --argjson upload "${hysteria2ClientUploadSpeed}" --argjson download "${hysteria2ClientDownloadSpeed}" \
        '{upload_mbps:$upload,download_mbps:$download}' >"${networkFile}.tmp" &&
        mv -f "${networkFile}.tmp" "${networkFile}"
}

# Read bandwidth from the core that owns the Hysteria2 inbound.
readSingBoxConfig() {
    tuicPort=
    hysteriaPort=
    hysteria2ClientUploadSpeed=
    hysteria2ClientDownloadSpeed=
    if [[ -n "${singBoxConfigPath}" ]]; then

        if [[ -f "${singBoxConfigPath}09_tuic_inbounds.json" ]]; then
            tuicPort=$(jq -r '.inbounds[0].listen_port' "${singBoxConfigPath}09_tuic_inbounds.json")
            tuicAlgorithm=$(jq -r '.inbounds[0].congestion_control' "${singBoxConfigPath}09_tuic_inbounds.json")
        fi
        if [[ -f "${singBoxConfigPath}06_hysteria2_inbounds.json" ]]; then
            singBoxHysteria2Port=$(jq -r '.inbounds[0].listen_port' "${singBoxConfigPath}06_hysteria2_inbounds.json")
            if [[ "${coreInstallType}" == "2" || ! -f "${configPath}06_hysteria2_inbounds.json" ]]; then
                hysteriaPort=${singBoxHysteria2Port}
                hysteria2ClientUploadSpeed=$(jq -r 'if .inbounds[0].down_mbps == null then 0 else .inbounds[0].down_mbps end' "${singBoxConfigPath}06_hysteria2_inbounds.json")
                hysteria2ClientDownloadSpeed=$(jq -r 'if .inbounds[0].up_mbps == null then 0 else .inbounds[0].up_mbps end' "${singBoxConfigPath}06_hysteria2_inbounds.json")
            fi
        fi
    fi
    if [[ "${coreInstallType}" == "1" && -f "${configPath}06_hysteria2_inbounds.json" ]]; then
        hysteriaPort=$(jq -r '.inbounds[0].port' "${configPath}06_hysteria2_inbounds.json")
        readXrayHysteria2Network || return 1
    fi
    if [[ -n "${hysteriaPort}" ]]; then
        [[ "${hysteria2ClientUploadSpeed}" =~ ^[0-9]+([.][0-9]+)?$ ]] || hysteria2ClientUploadSpeed=0
        [[ "${hysteria2ClientDownloadSpeed}" =~ ^[0-9]+([.][0-9]+)?$ ]] || hysteria2ClientDownloadSpeed=0
    fi
}

# 读取上次安装的配置
readLastInstallationConfig() {
    # TLS setup can stop either service before the new configuration is built.
    local runningCore
    reinstallRunningCores=,
    for runningCore in xray sing-box; do
        if pgrep -f "^/etc/v2ray-agent/$runningCore/$runningCore([[:space:]]|$)" >/dev/null; then
            reinstallRunningCores+="$runningCore,"
        fi
    done
    if [[ -n "${configPath}" ]]; then
        read -r -p "读取到上次安装的配置，是否使用 ？[y/n]:" lastInstallationConfigStatus
        if [[ "${lastInstallationConfigStatus}" == "y" ]]; then
            lastInstallationConfig=true
        fi
    fi
}
# 卸载 sing-box
unInstallSingBox() {
    local type=$1
    local hoppingTarget=${singBoxHysteria2Port}
    [[ "${type}" != tuic ]] || hoppingTarget=${singBoxTuicPort}
    deletePortHoppingRules "${type}" '' '' "${hoppingTarget}" || return 1
    if [[ -n "${singBoxConfigPath}" ]]; then
        if [[ "${type}" == "tuic" && -f "${singBoxConfigPath}09_tuic_inbounds.json" ]]; then
            rm -f "${singBoxConfigPath}09_tuic_inbounds.json"
            echoContent green " ---> 删除sing-box tuic配置成功"
        fi

        if [[ "${type}" == "hysteria2" && -f "${singBoxConfigPath}06_hysteria2_inbounds.json" ]]; then
            rm -f "${singBoxConfigPath}06_hysteria2_inbounds.json"
            echoContent green " ---> 删除sing-box hysteria2配置成功"
        fi
        rm -f /etc/v2ray-agent/sing-box/conf/config.json
    fi

    readInstallType

    if [[ -n "${singBoxConfigPath}" ]]; then
        echoContent yellow " ---> 检测到有其他配置，保留sing-box核心"
        handleSingBox stop
        handleSingBox start
    else
        removeCoreService sing-box || return 1
        rm -rf /etc/v2ray-agent/sing-box/*
        echoContent green " ---> sing-box 卸载完成"
    fi
}

# 检查文件目录以及path路径
readConfigHostPathUUID() {
    currentPath=
    currentDefaultPort=
    currentUUID=
    currentClients=
    currentHost=
    currentPort=
    currentCDNAddress=
    singBoxVMessWSPath=
    singBoxVLESSWSPath=
    singBoxVMessHTTPUpgradePath=

    if [[ "${coreInstallType}" == "1" ]]; then

        # 安装
        if [[ -n "${frontingType}" ]]; then
            currentHost=$(jq -r .inbounds[0].streamSettings.tlsSettings.certificates[0].certificateFile ${configPath}${frontingType}.json | awk -F '[t][l][s][/]' '{print $2}' | awk -F '[.][c][r][t]' '{print $1}')

            currentPort=$(jq .inbounds[0].port ${configPath}${frontingType}.json)

            local defaultPortFile=
            defaultPortFile=$(find ${configPath}* | grep "default")

            if [[ -n "${defaultPortFile}" ]]; then
                currentDefaultPort=$(echo "${defaultPortFile}" | awk -F [_] '{print $4}')
            else
                currentDefaultPort=$(jq -r .inbounds[0].port ${configPath}${frontingType}.json)
            fi
            currentUUID=$(jq -r .inbounds[0].settings.clients[0].id ${configPath}${frontingType}.json)
            currentClients=$(jq -r .inbounds[0].settings.clients ${configPath}${frontingType}.json)
        fi

        if [[ -z "${frontingType}" && -f "${configPath}06_hysteria2_inbounds.json" ]] && echo "${currentInstallProtocolType}" | grep -q ",6,"; then
            local hysteriaConfig="${configPath}06_hysteria2_inbounds.json"
            currentHost=$(jq -r '.inbounds[0].streamSettings.tlsSettings.serverName // empty' "${hysteriaConfig}")
            if [[ -z "${currentHost}" ]]; then
                currentHost=$(jq -r '.inbounds[0].streamSettings.tlsSettings.certificates[0].certificateFile // empty' "${hysteriaConfig}" | sed -E 's#^.*/##; s#\.crt$##')
            fi
            currentPort=$(jq -r '.inbounds[0].port' "${hysteriaConfig}")
            currentDefaultPort=${currentPort}
            currentUUID=$(jq -r '.inbounds[0].settings.users[0].auth // empty' "${hysteriaConfig}")
            currentClients=$(jq -c '.inbounds[0].settings.users // []' "${hysteriaConfig}")
        fi

        # reality
        if echo ${currentInstallProtocolType} | grep -q ",7,"; then

            currentClients=$(jq -r .inbounds[1].settings.clients ${configPath}07_VLESS_vision_reality_inbounds.json)
            currentUUID=$(jq -r .inbounds[1].settings.clients[0].id ${configPath}07_VLESS_vision_reality_inbounds.json)
            xrayVLESSRealityVisionPort=$(jq -r .inbounds[0].port ${configPath}07_VLESS_vision_reality_inbounds.json)
            if [[ "${currentPort}" == "${xrayVLESSRealityVisionPort}" ]]; then
                xrayVLESSRealityVisionPort="${currentDefaultPort}"
            fi
        fi
        # reality xhttp
        if echo ${currentInstallProtocolType} | grep -q ",12,"; then

            currentClients=$(jq -r .inbounds[0].settings.clients ${configPath}12_VLESS_XHTTP_inbounds.json)
            currentUUID=$(jq -r .inbounds[0].settings.clients[0].id ${configPath}12_VLESS_XHTTP_inbounds.json)
            xrayVLESSRealityXHTTPort=$(jq -r .inbounds[0].port ${configPath}12_VLESS_XHTTP_inbounds.json)
            if [[ "${currentPort}" == "${xrayVLESSRealityXHTTPort}" ]]; then
                xrayVLESSRealityXHTTPort="${currentDefaultPort}"
            fi
            currentPath=$(jq -r .inbounds[0].streamSettings.xhttpSettings.path ${configPath}12_VLESS_XHTTP_inbounds.json | awk -F "[/]" '{print $2}' | awk -F "[x][H][T][T][P]" '{print $1}')
        fi
        if echo ${currentInstallProtocolType} | grep -q ",14," && [[ -f "${configPath}14_VLESS_XHTTP_TLS_inbounds.json" ]]; then
            local xhttpTLSConfig="${configPath}14_VLESS_XHTTP_TLS_inbounds.json"
            currentClients=$(jq -c '.inbounds[0].settings.clients' "${xhttpTLSConfig}")
            currentUUID=$(jq -r '.inbounds[0].settings.clients[0].id // empty' "${xhttpTLSConfig}")
            currentHost=$(jq -r '.inbounds[0].streamSettings.tlsSettings.serverName // .inbounds[0].streamSettings.xhttpSettings.host // empty' "${xhttpTLSConfig}")
            currentPort=$(jq -r '.inbounds[1].port' "${xhttpTLSConfig}")
            xrayVLESSXHTTPTLSPort=${currentPort}
            currentPath=$(jq -r '.inbounds[0].streamSettings.xhttpSettings.path' "${xhttpTLSConfig}" | sed -E 's#^/##; s#xHTTP$##')
        fi
    elif [[ "${coreInstallType}" == "2" ]]; then
        if [[ -n "${frontingType}" ]]; then
            currentHost=$(jq -r .inbounds[0].tls.server_name ${configPath}${frontingType}.json)
            if echo ${currentInstallProtocolType} | grep -q ",11," && [[ "${currentHost}" == "null" ]]; then
                currentHost=$(grep 'server_name' "${nginxConfigPath}sing_box_VMess_HTTPUpgrade.conf" 2>/dev/null | awk '{print $2}')
                currentHost=${currentHost//;/}
            fi
            currentUUID=$(jq -r .inbounds[0].users[0].uuid ${configPath}${frontingType}.json)
            currentClients=$(jq -r .inbounds[0].users ${configPath}${frontingType}.json)
        elif [[ -n "${frontingTypeReality}" ]]; then
            currentUUID=$(jq -r .inbounds[0].users[0].uuid ${configPath}${frontingTypeReality}.json)
            currentClients=$(jq -r .inbounds[0].users ${configPath}${frontingTypeReality}.json)
        fi
    fi

    # 读取path
    if [[ -n "${configPath}" && -n "${frontingType}" ]]; then
        if [[ "${coreInstallType}" == "1" ]]; then
            local fallback
            fallback=$(jq -r -c '.inbounds[0].settings.fallbacks[]|select(.path)' ${configPath}${frontingType}.json | head -1)

            local path
            path=$(echo "${fallback}" | jq -r .path | awk -F "[/]" '{print $2}')

            if [[ $(echo "${fallback}" | jq -r .dest) == 31297 ]]; then
                currentPath=$(echo "${path}" | awk -F "[w][s]" '{print $1}')
            elif [[ $(echo "${fallback}" | jq -r .dest) == 31299 ]]; then
                currentPath=$(echo "${path}" | awk -F "[v][w][s]" '{print $1}')
            fi

            # 尝试读取alpn h2 Path
            if [[ -z "${currentPath}" ]]; then
                dest=$(jq -r -c '.inbounds[0].settings.fallbacks[]|select(.alpn)|.dest' ${configPath}${frontingType}.json | head -1)
                if [[ "${dest}" == "31302" || "${dest}" == "31304" ]]; then
                    # checkBTPanel
                    # check1Panel
                    if [[ -f "${nginxConfigPath}alone.conf" ]] && grep -q "trojangrpc {" "${nginxConfigPath}alone.conf"; then
                        currentPath=$(grep "trojangrpc {" "${nginxConfigPath}alone.conf" 2>/dev/null | awk -F "[/]" '{print $2}' | awk -F "[t][r][o][j][a][n]" '{print $1}')
                    elif [[ -f "${nginxConfigPath}alone.conf" ]] && grep -q "grpc {" "${nginxConfigPath}alone.conf"; then
                        currentPath=$(grep "grpc {" "${nginxConfigPath}alone.conf" 2>/dev/null | head -1 | awk -F "[/]" '{print $2}' | awk -F "[g][r][p][c]" '{print $1}')
                    fi
                fi
            fi
            if [[ -z "${currentPath}" && -f "${configPath}12_VLESS_XHTTP_inbounds.json" ]]; then
                currentPath=$(jq -r .inbounds[0].streamSettings.xhttpSettings.path "${configPath}12_VLESS_XHTTP_inbounds.json" | awk -F "[x][H][T][T][P]" '{print $1}' | awk -F "[/]" '{print $2}')
            fi
            if [[ -z "${currentPath}" && -f "${configPath}14_VLESS_XHTTP_TLS_inbounds.json" ]]; then
                currentPath=$(jq -r '.inbounds[0].streamSettings.xhttpSettings.path' "${configPath}14_VLESS_XHTTP_TLS_inbounds.json" | sed -E 's#^/##; s#xHTTP$##')
            fi
        elif [[ "${coreInstallType}" == "2" && -f "${singBoxConfigPath}05_VMess_WS_inbounds.json" ]]; then
            singBoxVMessWSPath=$(jq -r .inbounds[0].transport.path "${singBoxConfigPath}05_VMess_WS_inbounds.json")
            currentPath=$(jq -r .inbounds[0].transport.path "${singBoxConfigPath}05_VMess_WS_inbounds.json" | awk -F "[/]" '{print $2}')
        fi
        if [[ "${coreInstallType}" == "2" && -f "${singBoxConfigPath}03_VLESS_WS_inbounds.json" ]]; then
            singBoxVLESSWSPath=$(jq -r .inbounds[0].transport.path "${singBoxConfigPath}03_VLESS_WS_inbounds.json")
            currentPath=$(jq -r .inbounds[0].transport.path "${singBoxConfigPath}03_VLESS_WS_inbounds.json" | awk -F "[/]" '{print $2}')
            currentPath=${currentPath::-2}
        fi
        if [[ "${coreInstallType}" == "2" && -f "${singBoxConfigPath}11_VMess_HTTPUpgrade_inbounds.json" ]]; then
            singBoxVMessHTTPUpgradePath=$(jq -r .inbounds[0].transport.path "${singBoxConfigPath}11_VMess_HTTPUpgrade_inbounds.json")
            currentPath=$(jq -r .inbounds[0].transport.path "${singBoxConfigPath}11_VMess_HTTPUpgrade_inbounds.json" | awk -F "[/]" '{print $2}')
        fi
    fi
    if [[ -f "/etc/v2ray-agent/cdn" ]] && [[ -n "$(head -1 /etc/v2ray-agent/cdn)" ]]; then
        currentCDNAddress=$(head -1 /etc/v2ray-agent/cdn)
    else
        currentCDNAddress="${currentHost}"
    fi
}

# 读取本机 TLS 证书状态（设置 tlsCertDomain / tlsCertRemainingDays / tlsCertSummary）
getTlsCertStatus() {
    tlsCertDomain=""
    tlsCertRemainingDays=""
    tlsCertSummary="免证书/未配置"

    local checkDomain="${currentHost}"
    if [[ -z "${checkDomain}" && -n "${tlsDomain}" ]]; then
        checkDomain="${tlsDomain}"
    fi

    local certPath=""
    if [[ -n "${checkDomain}" && -s "/etc/v2ray-agent/tls/${checkDomain}.crt" ]]; then
        certPath="/etc/v2ray-agent/tls/${checkDomain}.crt"
    elif [[ -d "/etc/v2ray-agent/tls" ]]; then
        certPath=$(find /etc/v2ray-agent/tls -maxdepth 1 -type f -name "*.crt" -size +0c 2>/dev/null | head -n 1)
        if [[ -n "${certPath}" ]]; then
            checkDomain=$(basename "${certPath}" .crt)
        fi
    fi

    if [[ -z "${certPath}" && -n "${checkDomain}" && -s "$HOME/.acme.sh/${checkDomain}_ecc/${checkDomain}.cer" ]]; then
        certPath="$HOME/.acme.sh/${checkDomain}_ecc/${checkDomain}.cer"
    fi

    if [[ -z "${certPath}" || ! -s "${certPath}" ]]; then
        return 1
    fi

    tlsCertDomain="${checkDomain}"
    local notAfter expiryTime currentTime remainingSeconds
    notAfter=$(openssl x509 -in "${certPath}" -noout -enddate 2>/dev/null)
    notAfter=${notAfter#notAfter=}
    if [[ -z "${notAfter}" ]]; then
        tlsCertSummary="解析失败"
        return 1
    fi
    expiryTime=$(date +%s -d "${notAfter}" 2>/dev/null)
    if [[ -z "${expiryTime}" ]]; then
        tlsCertSummary="已配置(日期格式不支持)"
        return 0
    fi
    currentTime=$(date +%s)
    remainingSeconds=$((expiryTime - currentTime))
    if ((remainingSeconds <= 0)); then
        tlsCertRemainingDays=0
        tlsCertSummary="已过期"
        return 2
    fi
    tlsCertRemainingDays=$(((remainingSeconds + 86399) / 86400))
    if ((tlsCertRemainingDays <= ${sslRenewalThresholdDays:-30})); then
        tlsCertSummary="剩余 ${tlsCertRemainingDays} 天(即将到期)"
    else
        tlsCertSummary="剩余 ${tlsCertRemainingDays} 天(有效)"
    fi
    return 0
}

# 状态展示
showInstallStatus() {
    if [[ -n "${coreInstallType}" ]]; then
        local xrayUp=false singBoxUp=false dualCoreInstalled=false
        [[ -n $(pgrep -f "xray/xray" 2>/dev/null) ]] && xrayUp=true
        [[ -n $(pgrep -f "sing-box/sing-box" 2>/dev/null) ]] && singBoxUp=true
        if [[ "${coreInstallType}" == "1" && -n "${singBoxConfigPath}" ]] && { [[ -f "${singBoxConfigPath}06_hysteria2_inbounds.json" ]] || [[ -f "${singBoxConfigPath}09_tuic_inbounds.json" ]] || [[ -f "${singBoxConfigPath}20_socks5_inbounds.json" ]]; }; then
            dualCoreInstalled=true
        fi

        local coreStatusText="" coreColor="red"
        if [[ "${coreInstallType}" == "1" ]]; then
            if [[ "${dualCoreInstalled}" == "true" ]]; then
                if [[ "${xrayUp}" == "true" && "${singBoxUp}" == "true" ]]; then
                    coreStatusText="Xray + sing-box [双核运行中]"
                    coreColor="green"
                elif [[ "${xrayUp}" == "true" ]]; then
                    coreStatusText="Xray [运行中] / sing-box [未运行]"
                    coreColor="yellow"
                else
                    coreStatusText="Xray [未运行]"
                    coreColor="red"
                fi
            else
                if [[ "${xrayUp}" == "true" ]]; then
                    coreStatusText="Xray-core [运行中]"
                    coreColor="green"
                else
                    coreStatusText="Xray-core [未运行]"
                    coreColor="red"
                fi
            fi
        elif [[ "${coreInstallType}" == "2" ]]; then
            if [[ "${singBoxUp}" == "true" ]]; then
                coreStatusText="sing-box [运行中]"
                coreColor="green"
            else
                coreStatusText="sing-box [未运行]"
                coreColor="red"
            fi
        fi

        local nginxStatusText="未启用"
        if [[ -n $(pgrep -x "nginx" 2>/dev/null || pgrep -f "/nginx" 2>/dev/null) ]]; then
            nginxStatusText="运行中"
        elif command -v nginx >/dev/null 2>&1 || [[ -x /usr/sbin/nginx || -x /usr/local/nginx/sbin/nginx ]]; then
            nginxStatusText="未运行"
        fi

        getTlsCertStatus >/dev/null 2>&1
        echoContent "${coreColor}" "  运行核心 : ${coreStatusText}  |  Nginx: ${nginxStatusText}  |  证书: ${tlsCertSummary}"

        # 读取协议类型
        readInstallProtocolType

        local -a protoList=()
        local p0="${currentPort}" p4="${currentPort}" p6="${xrayHysteria2Port:-${singBoxHysteria2Port}}" p7="${xrayVLESSRealityPort}"
        if [[ "${coreInstallType}" == "1" ]]; then
            [[ -f "${configPath}02_VLESS_TCP_inbounds.json" ]] && p0=$(jq -r '.inbounds[0].port // empty' "${configPath}02_VLESS_TCP_inbounds.json" 2>/dev/null)
            [[ -f "${configPath}04_trojan_TCP_inbounds.json" ]] && p4=$(jq -r '.inbounds[0].port // empty' "${configPath}04_trojan_TCP_inbounds.json" 2>/dev/null)
        elif [[ "${coreInstallType}" == "2" ]]; then
            p0="${singBoxVLESSVisionPort}"
            p4="${singBoxTrojanPort}"
            p7="${singBoxVLESSRealityVisionPort}"
        fi

        if echo "${currentInstallProtocolType}" | grep -q ",0,"; then protoList+=("VLESS+Vision(${p0:-443})"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",1,"; then protoList+=("VLESS+WS"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",2,"; then protoList+=("Trojan+gRPC"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",3,"; then protoList+=("VMess+WS"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",4,"; then protoList+=("Trojan+TCP(${p4:-443})"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",5,"; then protoList+=("VLESS+gRPC"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",6,"; then protoList+=("Hysteria2(UDP:${p6})"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",7,"; then protoList+=("Reality+Vision(${p7})"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",8,"; then protoList+=("Reality+gRPC(${singBoxVLESSRealityGRPCPort})"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",9,"; then protoList+=("TUIC(UDP:${singBoxTuicPort})"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",10,"; then protoList+=("Naive(${singBoxNaivePort})"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",11,"; then protoList+=("VMess+HTTPUp(${singBoxVMessHTTPUpgradePort})"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",12,"; then protoList+=("Reality+XHTTP(${xrayVLESSRealityXHTTPort})"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",13,"; then protoList+=("AnyTLS(${singBoxAnyTLSPort})"); fi
        if echo "${currentInstallProtocolType}" | grep -q ",14,"; then protoList+=("VLESS+XHTTP+TLS(${xrayVLESSXHTTPTLSPort})"); fi
        if [[ "${currentInstallProtocolType}" == *",20,"* ]]; then protoList+=("SOCKS5(${singBoxSocks5Port})"); fi

        if [[ ${#protoList[@]} -gt 0 ]]; then
            local joinedProtos="" p
            for p in "${protoList[@]}"; do
                if [[ -z "${joinedProtos}" ]]; then
                    joinedProtos="${p}"
                else
                    joinedProtos="${joinedProtos} | ${p}"
                fi
            done
            echoContent yellow "  已装协议 : ${joinedProtos}"
        else
            echoContent yellow "  已装协议 : 暂无"
        fi
        if echo "${currentInstallProtocolType}" | grep -q ",6," && declare -F isHysteria2SpeedSet >/dev/null 2>&1; then
            if isHysteria2SpeedSet "${hysteria2ClientDownloadSpeed}" || isHysteria2SpeedSet "${hysteria2ClientUploadSpeed}"; then
                echoContent yellow "  Hy2 模式 : Brutal (${hysteria2ClientDownloadSpeed:-0}/${hysteria2ClientUploadSpeed:-0}M)"
            else
                echoContent green  "  Hy2 模式 : 纯 BBR (不限速自适应)"
            fi
        fi
    else
        echoContent yellow "  当前状态 : 尚未安装任何代理核心与协议"
    fi
}

# Remove a core service without assuming that it matches coreInstallType.
removeCoreService() {
    local core=$1 unit="${1}.service" initScript="/etc/init.d/${1}" loadState
    case "${core}" in xray | sing-box) ;; *) return 2 ;; esac

    if [[ "${release}" == "alpine" ]]; then
        if [[ -f "${initScript}" ]]; then
            # Inactive services are already stopped; do not hide a real stop failure.
            if rc-service "${core}" status >/dev/null 2>&1; then
                rc-service "${core}" stop || return 1
            fi
        fi
        if [[ -e "/etc/runlevels/default/${core}" || -L "/etc/runlevels/default/${core}" ]]; then
            rc-update del "${core}" default || return 1
        fi
        rm -f "${initScript}" || return 1
    else
        if command -v systemctl >/dev/null 2>&1; then
            loadState=$(systemctl show -p LoadState --value "${unit}") || return 1
            if [[ -e "/etc/systemd/system/${unit}" || -L "/etc/systemd/system/${unit}" ||
                (-n "${loadState}" && "${loadState}" != not-found) ]]; then
                systemctl stop "${unit}" || return 1
                systemctl disable "${unit}" || return 1
                if systemctl is-active --quiet "${unit}"; then
                    echoContent red " ---> ${unit}: service is still active"
                    return 1
                fi
                # Package-owned units under /lib or /usr/lib are only disabled.
                rm -f "/etc/systemd/system/${unit}" || return 1
                systemctl daemon-reload || return 1
            fi
        elif [[ -e "/etc/systemd/system/${unit}" || -L "/etc/systemd/system/${unit}" ]]; then
            echoContent red " ---> ${unit}: systemctl is unavailable"
            return 1
        fi
    fi
    # A missing unit must not let cleanup delete files used by an orphan process.
    if pgrep -f "^/etc/v2ray-agent/${core}/${core}([[:space:]]|$)" >/dev/null 2>&1; then
        echoContent red " ---> ${core}: managed process is still running; cleanup stopped"
        return 1
    fi
    return 0
}

# 清理旧残留
cleanUp() {
    if [[ "$1" == "xrayDel" ]]; then
        removeCoreService xray || return 1
        rm -rf /etc/v2ray-agent/xray/*
    elif [[ "$1" == "singBoxDel" ]]; then
        removeCoreService sing-box || return 1
        rm -rf /etc/v2ray-agent/sing-box/* >/dev/null 2>&1
    else
        echoContent red " ---> cleanUp: 未知清理参数: $1"
        return 1
    fi
}

# Full installs only. Protocol additions keep existing routing and services.
reinstallCoreConfig() (
    local core=$1 mode=$2 step=$3 nginxMode=$4 root=/etc/v2ray-agent
    local oldCore=xray oldHandler=handleXray handler=handleSingBox cleanup=xrayDel
    local oldHyPort=${xrayHysteria2Port:-${singBoxHysteria2Port}} oldTuicPort=${singBoxTuicPort}
    local httpUpgrade="${nginxConfigPath:?}sing_box_VMess_HTTPUpgrade.conf"
    local files=("$root/socks5/routes.json" "$httpUpgrade")
    case "$core" in
    xray)
        oldCore=sing-box oldHandler=handleSingBox handler=handleXray cleanup=singBoxDel
        files+=("$root/xray/conf" "$root/xray/routing-policy.json" "$root/xray/hysteria2_network.json")
        ;;
    sing-box) files+=("$root/sing-box/conf/config" "$root/sing-box/conf/config.json") ;;
    *) return 1 ;;
    esac

    local backup index path oldRunning=false targetRunning=false
    backup=$(mktemp -d "$root/.reinstall.XXXXXX") || return 1
    for index in "${!files[@]}"; do
        path=${files[index]}
        if [[ -e "$path" || -L "$path" ]]; then
            cp -a "$path" "$backup/$index" || { rm -rf "$backup"; return 1; }
        fi
    done
    if [[ "$reinstallRunningCores" == *,"$oldCore",* ]] || pgrep -f "^$root/$oldCore/$oldCore([[:space:]]|$)" >/dev/null; then
        oldRunning=true
    fi
    if [[ "$reinstallRunningCores" == *,"$core",* ]] || pgrep -f "^$root/$core/$core([[:space:]]|$)" >/dev/null; then
        targetRunning=true
    fi

    restoreReinstallConfig() {
        trap - EXIT HUP INT TERM
        local failed=false
        "$handler" stop transaction || failed=true
        for index in "${!files[@]}"; do
            path=${files[index]}
            if [[ -e "$path" || -L "$path" ]]; then
                mv "$path" "$backup/failed-$index" || { failed=true; continue; }
            fi
            if [[ -e "$backup/$index" || -L "$backup/$index" ]]; then
                cp -a "$backup/$index" "$path" || failed=true
            fi
        done
        if [[ "$failed" == false ]]; then
            if [[ "$targetRunning" == true ]]; then "$handler" start transaction staged || failed=true; fi
            if [[ "$oldRunning" == true ]]; then "$oldHandler" start transaction staged || failed=true; fi
        fi
        if [[ "$failed" == true ]]; then
            echoContent red "$(socks5OutboundText '恢复失败，配置备份保留在' 'Recovery failed. Configuration backup saved in') $backup"
        else
            rm -rf "$backup"
        fi
        exit 1
    }
    trap restoreReinstallConfig EXIT
    trap 'exit 1' HUP INT TERM
    if [[ "$oldRunning" == true ]]; then "$oldHandler" stop transaction || return 1; fi
    "$handler" stop transaction || return 1
    if [[ "$core" == xray || ( "$mode" != all && "$selectCustomInstallType" != *,11,* ) ]]; then
        rm -f "$httpUpgrade" || return 1
    fi
    if [[ "$core" == xray ]]; then
        initXrayConfig "$mode" "$step" || return 1
        # The routing transaction already tested and published the complete confdir.
        handleXray start transaction staged || return 1
    else
        initSingBoxConfig "$mode" "$step" || return 1
        handleSingBox start transaction || return 1
    fi
    if [[ "$nginxMode" == start ]]; then handleNginx start || return 1; fi
    pgrep -f "^$root/$core/$core([[:space:]]|$)" >/dev/null || return 1

    # Only retire the previous service once the new installation is live.
    trap - EXIT HUP INT TERM
    rm -rf "$backup" || return 1
    cleanUp "$cleanup" || return 1
    if [[ ! -f "$root/$core/conf/06_hysteria2_inbounds.json" && ! -f "$root/$core/conf/config/06_hysteria2_inbounds.json" ]]; then
        deletePortHoppingRules hysteria2 '' '' "$oldHyPort" || return 1
    fi
    if [[ "$core" != sing-box || ! -f "$root/sing-box/conf/config/09_tuic_inbounds.json" ]]; then
        deletePortHoppingRules tuic '' '' "$oldTuicPort" || return 1
    fi
)
initVar "$1"
checkSystem
checkCPUVendor

readInstallType
readInstallProtocolType
readConfigHostPathUUID
readCustomPort
readSingBoxConfig
# -------------------------------------------------------------

# 初始化安装目录
mkdirTools() {
    mkdir -p /etc/v2ray-agent/tls
    mkdir -p /etc/v2ray-agent/subscribe_local/default
    mkdir -p /etc/v2ray-agent/subscribe_local/clashMeta

    mkdir -p /etc/v2ray-agent/subscribe_remote/default
    mkdir -p /etc/v2ray-agent/subscribe_remote/clashMeta

    mkdir -p /etc/v2ray-agent/subscribe/default
    mkdir -p /etc/v2ray-agent/subscribe/clashMetaProfiles
    mkdir -p /etc/v2ray-agent/subscribe/clashMeta

    mkdir -p /etc/v2ray-agent/subscribe/sing-box
    mkdir -p /etc/v2ray-agent/subscribe/sing-box_profiles
    mkdir -p /etc/v2ray-agent/subscribe_local/sing-box

    mkdir -p /etc/v2ray-agent/xray/conf
    mkdir -p /etc/v2ray-agent/xray/reality_scan
    mkdir -p /etc/v2ray-agent/xray/tmp
    mkdir -p /etc/systemd/system/
    mkdir -p /tmp/v2ray-agent-tls/

    mkdir -p /etc/v2ray-agent/warp

    mkdir -p /etc/v2ray-agent/sing-box/conf/config

    mkdir -p /usr/share/nginx/html/
}
# 检测root
checkRoot() {
    if [ "$(id -u)" -ne 0 ]; then
        #        sudoCMD="sudo"
        echo "检测到非 Root 用户，将使用 sudo 执行命令..."
    fi
}
# 安装工具包
installTools() {
    echoContent skyBlue "\n进度  $1/${totalProgress} : 安装工具"
    # installTools 可能在 menu() 创建其余目录之前运行。
    mkdir -p /etc/v2ray-agent
    touch /etc/v2ray-agent/install.log
    # 修复ubuntu个别系统问题
    if [[ "${release}" == "ubuntu" ]]; then
        dpkg --configure -a
    fi

    echoContent green " ---> 检查、安装更新【新机器会很慢，如长时间无反应，请手动停止后重新执行】"

    if [[ "${release}" != "centos" ]]; then
        ${upgrade} >/etc/v2ray-agent/install.log 2>&1
    fi

    if grep <"/etc/v2ray-agent/install.log" -q "changed"; then
        ${updateReleaseInfoChange} >/dev/null 2>&1
    fi

    if [[ "${release}" == "centos" ]]; then
        rm -rf /var/run/yum.pid
        ${installType} epel-release >/dev/null 2>&1
    fi

    if ! sudo --version >/dev/null 2>&1; then
        echoContent green " ---> 安装sudo"
        ${installType} sudo >/dev/null 2>&1
    fi

    if ! wget --help >/dev/null 2>&1; then
        echoContent green " ---> 安装wget"
        ${installType} wget >/dev/null 2>&1
    fi

    #    if ! command -v netfilter-persistent >/dev/null 2>&1; then
    #        if [[ "${release}" != "centos" ]]; then
    #            echoContent green " ---> 安装iptables"
    #            echo "iptables-persistent iptables-persistent/autosave_v4 boolean true" | sudo debconf-set-selections
    #            echo "iptables-persistent iptables-persistent/autosave_v6 boolean true" | sudo debconf-set-selections
    #            ${installType} iptables-persistent >/dev/null 2>&1
    #        fi
    #    fi

    if ! curl --help >/dev/null 2>&1; then
        echoContent green " ---> 安装curl"
        ${installType} curl >/dev/null 2>&1
    fi

    if ! unzip >/dev/null 2>&1; then
        echoContent green " ---> 安装unzip"
        ${installType} unzip >/dev/null 2>&1
    fi

    if ! socat -h >/dev/null 2>&1; then
        echoContent green " ---> 安装socat"
        ${installType} socat >/dev/null 2>&1
    fi

    if ! tar --help >/dev/null 2>&1; then
        echoContent green " ---> 安装tar"
        ${installType} tar >/dev/null 2>&1
    fi

    if ! crontab -l >/dev/null 2>&1; then
        echoContent green " ---> 安装crontabs"
        if [[ "${release}" == "ubuntu" || "${release}" == "debian" ]]; then
            ${installType} cron >/dev/null 2>&1
        else
            ${installType} crontabs >/dev/null 2>&1
        fi
    fi
    if ! jq --help >/dev/null 2>&1; then
        echoContent green " ---> 安装jq"
        ${installType} jq >/dev/null 2>&1
    fi

    if ! command -v ld >/dev/null 2>&1; then
        echoContent green " ---> 安装binutils"
        ${installType} binutils >/dev/null 2>&1
    fi

    if ! openssl help >/dev/null 2>&1; then
        echoContent green " ---> 安装openssl"
        ${installType} openssl >/dev/null 2>&1
    fi

    if ! ping6 --help >/dev/null 2>&1; then
        echoContent green " ---> 安装ping6"
        ${installType} inetutils-ping >/dev/null 2>&1
    fi

    if ! qrencode --help >/dev/null 2>&1; then
        echoContent green " ---> 安装qrencode"
        ${installType} qrencode >/dev/null 2>&1
    fi

    if ! command -v lsb_release >/dev/null 2>&1; then
        if [[ "${release}" == "ubuntu" || "${release}" == "debian" ]]; then
            ${installType} lsb-release >/dev/null 2>&1
        elif [[ "${release}" == "centos" ]]; then
            ${installType} redhat-lsb-core >/dev/null 2>&1
        else
            ${installType} lsb-release >/dev/null 2>&1
        fi
    fi

    if ! lsof -h >/dev/null 2>&1; then
        echoContent green " ---> 安装lsof"
        ${installType} lsof >/dev/null 2>&1
    fi

    if ! dig -h >/dev/null 2>&1; then
        echoContent green " ---> 安装dig"
        if echo "${installType}" | grep -qw "apt"; then
            ${installType} dnsutils >/dev/null 2>&1
        elif echo "${installType}" | grep -qw "yum"; then
            ${installType} bind-utils >/dev/null 2>&1
        elif echo "${installType}" | grep -qw "apk"; then
            ${installType} bind-tools >/dev/null 2>&1
        fi
    fi

    # 检测nginx版本，并提供是否卸载的选项
    if echo "${selectCustomInstallType}" | grep -qwE ",7,|,8,|,7,8,|,12,|,7,12,"; then
        echoContent green " ---> 检测到无需依赖Nginx的服务，跳过安装"
    else
        if ! command -v nginx >/dev/null 2>&1; then
            echoContent green " ---> 安装nginx"
            installNginxTools || return 1
        else
            local nginxMajor nginxMinor
            nginxVersion=$(nginx -v 2>&1) || nginxVersion=
            read -r nginxMajor nginxMinor < <(printf '%s\n' "${nginxVersion}" | sed -nE 's@^.*nginx/([0-9]+)\.([0-9]+).*@\1 \2@p')
            if ! [[ "${nginxMajor}" =~ ^[0-9]+$ && "${nginxMinor}" =~ ^[0-9]+$ ]]; then
                echoContent yellow " ---> 无法可靠读取Nginx版本，跳过版本重装检查"
            elif ((nginxMajor < 1 || (nginxMajor == 1 && nginxMinor < 14))); then
                read -r -p "读取到当前的Nginx版本不支持gRPC，会导致安装失败，是否卸载Nginx后重新安装 ？[y/n]:" unInstallNginxStatus
                if [[ "${unInstallNginxStatus}" == "y" ]]; then
                    ${removeType} nginx >/dev/null 2>&1
                    echoContent yellow " ---> nginx卸载完成"
                    echoContent green " ---> 安装nginx"
                    installNginxTools >/dev/null 2>&1 || return 1
                else
                    return 1
                fi
            fi
        fi
    fi

    #    if ! command -v semanage >/dev/null 2>&1 && [[ "${release}" == "centos" ]]; then
    #        if command -v getenforce >/dev/null 2>&1 && [ "$(getenforce)" == "Enforcing" ]; then
    #            if [[ "${centosVersion}" == "7" ]]; then
    #                policyCoreUtils="policycoreutils-python"
    #            elif [[ "${centosVersion}" == "8" || "${centosVersion}" == "9" || "${centosVersion}" == "10" ]]; then
    #                policyCoreUtils="policycoreutils-python-utils"
    #            fi
    #            echoContent green " ---> 安装semanage"
    #
    #            if [[ -n "${policyCoreUtils}" ]]; then
    #                ${installType} bash-completion >/dev/null 2>&1
    #                ${installType} ${policyCoreUtils} >/dev/null 2>&1
    #            fi
    #            if [[ -n $(which semanage) ]]; then
    #                semanage port -a -t http_port_t -p tcp 31300
    #            fi
    #        fi
    #    fi

    if [[ "${selectCustomInstallType}" == "7" ]]; then
        echoContent green " ---> 检测到无需依赖证书的服务，跳过安装"
    else
        if [[ ! -d "$HOME/.acme.sh" ]] || [[ -d "$HOME/.acme.sh" && -z $(find "$HOME/.acme.sh/acme.sh") ]]; then
            echoContent green " ---> 安装acme.sh"
            curl -s https://get.acme.sh | sh >/etc/v2ray-agent/tls/acme.log 2>&1

            if [[ ! -d "$HOME/.acme.sh" ]] || [[ -z $(find "$HOME/.acme.sh/acme.sh") ]]; then
                echoContent red "  acme安装失败--->"
                tail -n 100 /etc/v2ray-agent/tls/acme.log
                echoContent yellow "错误排查:"
                echoContent red "  1.获取Github文件失败，请等待Github恢复后尝试，恢复进度可查看 [https://www.githubstatus.com/]"
                echoContent red "  2.acme.sh脚本出现bug，可查看[https://github.com/acmesh-official/acme.sh] issues"
                echoContent red "  3.如纯IPv6机器，请设置NAT64,可执行下方命令，如果添加下方命令还是不可用，请尝试更换其他NAT64"
                echoContent skyBlue "  sed -i \"1i\\\nameserver 2a00:1098:2b::1\\\nnameserver 2a00:1098:2c::1\\\nnameserver 2a01:4f8:c2c:123f::1\\\nnameserver 2a01:4f9:c010:3f02::1\" /etc/resolv.conf"
                return 1
            fi
        fi
    fi

}
# 开机启动
bootStartup() {
    local serviceName=$1
    if [[ "${release}" == "alpine" ]]; then
        rc-update add "${serviceName}" default
    else
        systemctl daemon-reload
        systemctl enable "${serviceName}"
    fi
}
# 安装Nginx
installNginxTools() {

    if [[ "${release}" == "debian" ]]; then
        sudo apt install gnupg2 ca-certificates lsb-release -y >/dev/null 2>&1
        echo "deb http://nginx.org/packages/mainline/debian $(lsb_release -cs) nginx" | sudo tee /etc/apt/sources.list.d/nginx.list >/dev/null 2>&1
        echo -e "Package: *\nPin: origin nginx.org\nPin: release o=nginx\nPin-Priority: 900\n" | sudo tee /etc/apt/preferences.d/99nginx >/dev/null 2>&1
        if ! curl -fsSL -o /tmp/nginx_signing.key https://nginx.org/keys/nginx_signing.key >/dev/null 2>&1 ||
            ! sudo mv /tmp/nginx_signing.key /etc/apt/trusted.gpg.d/nginx_signing.asc; then
            rm -f /tmp/nginx_signing.key
            echoContent red " ---> Nginx GPG 密钥下载或写入失败"
            return 1
        fi
        sudo apt update >/dev/null 2>&1

    elif [[ "${release}" == "ubuntu" ]]; then
        sudo apt install gnupg2 ca-certificates lsb-release -y >/dev/null 2>&1
        echo "deb http://nginx.org/packages/mainline/ubuntu $(lsb_release -cs) nginx" | sudo tee /etc/apt/sources.list.d/nginx.list >/dev/null 2>&1
        echo -e "Package: *\nPin: origin nginx.org\nPin: release o=nginx\nPin-Priority: 900\n" | sudo tee /etc/apt/preferences.d/99nginx >/dev/null 2>&1
        if ! curl -fsSL -o /tmp/nginx_signing.key https://nginx.org/keys/nginx_signing.key >/dev/null 2>&1 ||
            ! sudo mv /tmp/nginx_signing.key /etc/apt/trusted.gpg.d/nginx_signing.asc; then
            rm -f /tmp/nginx_signing.key
            echoContent red " ---> Nginx GPG 密钥下载或写入失败"
            return 1
        fi
        sudo apt update >/dev/null 2>&1

    elif [[ "${release}" == "centos" ]]; then
        ${installType} yum-utils >/dev/null 2>&1
        cat <<EOF >/etc/yum.repos.d/nginx.repo
[nginx-stable]
name=nginx stable repo
baseurl=http://nginx.org/packages/centos/\$releasever/\$basearch/
gpgcheck=1
enabled=1
gpgkey=https://nginx.org/keys/nginx_signing.key
module_hotfixes=true

[nginx-mainline]
name=nginx mainline repo
baseurl=http://nginx.org/packages/mainline/centos/\$releasever/\$basearch/
gpgcheck=1
enabled=0
gpgkey=https://nginx.org/keys/nginx_signing.key
module_hotfixes=true
EOF
        sudo yum-config-manager --enable nginx-mainline >/dev/null 2>&1
    elif [[ "${release}" == "alpine" ]]; then
        rm -f "${nginxConfigPath}default.conf"
    fi
    if ! ${installType} nginx >/dev/null 2>&1; then
        echoContent red " ---> Nginx安装失败"
        return 1
    fi
    bootStartup nginx || return 1
}

# 安装warp
installWarp() {
    if [[ "${cpuVendor}" == "arm" ]]; then
        echoContent red " ---> 官方WARP客户端不支持ARM架构"
        exit 0
    fi

    ${installType} gnupg2 -y >/dev/null 2>&1
    if [[ "${release}" == "debian" ]]; then
        curl -s https://pkg.cloudflareclient.com/pubkey.gpg | sudo apt-key add - >/dev/null 2>&1
        echo "deb http://pkg.cloudflareclient.com/ $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/cloudflare-client.list >/dev/null 2>&1
        sudo apt update >/dev/null 2>&1

    elif [[ "${release}" == "ubuntu" ]]; then
        curl -s https://pkg.cloudflareclient.com/pubkey.gpg | sudo apt-key add - >/dev/null 2>&1
        echo "deb http://pkg.cloudflareclient.com/ focal main" | sudo tee /etc/apt/sources.list.d/cloudflare-client.list >/dev/null 2>&1
        sudo apt update >/dev/null 2>&1

    elif [[ "${release}" == "centos" ]]; then
        ${installType} yum-utils >/dev/null 2>&1
        sudo rpm -ivh "http://pkg.cloudflareclient.com/cloudflare-release-el${centosVersion}.rpm" >/dev/null 2>&1
    fi

    echoContent green " ---> 安装WARP"
    ${installType} cloudflare-warp >/dev/null 2>&1
    if [[ -z $(which warp-cli) ]]; then
        echoContent red " ---> 安装WARP失败"
        exit 0
    fi
    systemctl enable warp-svc
    warp-cli --accept-tos register
    warp-cli --accept-tos set-mode proxy
    warp-cli --accept-tos set-proxy-port 31303
    warp-cli --accept-tos connect
    warp-cli --accept-tos enable-always-on

    local warpStatus=
    warpStatus=$(curl -s --socks5 127.0.0.1:31303 https://www.cloudflare.com/cdn-cgi/trace | grep "warp" | cut -d "=" -f 2)

    if [[ "${warpStatus}" == "on" ]]; then
        echoContent green " ---> WARP启动成功"
    fi
}

# 通过dns检查域名的IP
checkDNSIP() {
    local domain=$1
    local dnsIP=
    ipType=4
    dnsIP=$(dig @1.1.1.1 +time=2 +short "${domain}" | grep -E "^(([0-9]|[1-9][0-9]|1[0-9]{2}|2[0-4][0-9]|25[0-5])\.){3}([0-9]|[1-9][0-9]|1[0-9]{2}|2[0-4][0-9]|25[0-5])$")
    if [[ -z "${dnsIP}" ]]; then
        dnsIP=$(dig @8.8.8.8 +time=2 +short "${domain}" | grep -E "^(([0-9]|[1-9][0-9]|1[0-9]{2}|2[0-4][0-9]|25[0-5])\.){3}([0-9]|[1-9][0-9]|1[0-9]{2}|2[0-4][0-9]|25[0-5])$")
    fi
    if echo "${dnsIP}" | grep -q "timed out" || [[ -z "${dnsIP}" ]]; then
        echo
        echoContent red " ---> 无法通过DNS获取域名 IPv4 地址"
        echoContent green " ---> 尝试检查域名 IPv6 地址"
        dnsIP=$(dig @2606:4700:4700::1111 +time=2 aaaa +short "${domain}")
        ipType=6
        if echo "${dnsIP}" | grep -q "network unreachable" || [[ -z "${dnsIP}" ]]; then
            echoContent red " ---> 无法通过DNS获取域名IPv6地址，退出安装"
            exit 0
        fi
    fi
    local publicIP=

    publicIP=$(getPublicIP "${ipType}")
    if [[ "${publicIP}" != "${dnsIP}" ]]; then
        echoContent red " ---> 域名解析IP与当前服务器IP不一致\n"
        echoContent yellow " ---> 请检查域名解析是否生效以及正确"
        echoContent green " ---> 当前VPS IP：${publicIP}"
        echoContent green " ---> DNS解析 IP：${dnsIP}"
        exit 0
    else
        echoContent green " ---> 域名IP校验通过"
    fi
}
# 检查端口实际开放状态
restorePortCheckCores() {
    local xrayWasRunning=$1 sbWasRunning=$2
    if [[ "${sbWasRunning}" == "true" ]]; then
        if ! handleSingBox start >/dev/null 2>&1; then
            echoContent red " ---> [警告] 恢复启动 sing-box 核心失败，请手动检查服务状态"
        fi
    fi
    if [[ "${xrayWasRunning}" == "true" ]]; then
        if ! handleXray start >/dev/null 2>&1; then
            echoContent red " ---> [警告] 恢复启动 Xray 核心失败，请手动检查服务状态"
        fi
    fi
}

checkPortOpen() {
    local xrayWasRunning=false sbWasRunning=false
    if pgrep -f "/etc/v2ray-agent/xray/xray" >/dev/null 2>&1; then
        xrayWasRunning=true
    fi
    if pgrep -f "/etc/v2ray-agent/sing-box/sing-box" >/dev/null 2>&1; then
        sbWasRunning=true
    fi
    handleSingBox stop >/dev/null 2>&1
    handleXray stop >/dev/null 2>&1

    local port=$1
    local domain=$2
    local checkPortOpenResult=
    allowPort "${port}"

    if [[ -z "${btDomain}" ]]; then

        if ! handleNginx stop; then
            echoContent red " ---> 无法停止Nginx，退出端口检测"
            restorePortCheckCores "${xrayWasRunning}" "${sbWasRunning}"
            return 1
        fi
        # 初始化nginx配置
        touch ${nginxConfigPath}checkPortOpen.conf
        local listenIPv6PortConfig=

        if [[ -n $(curl -s -6 -m 4 http://www.cloudflare.com/cdn-cgi/trace | grep "ip" | cut -d "=" -f 2) ]]; then
            listenIPv6PortConfig="listen [::]:${port};"
        fi
        cat <<EOF >${nginxConfigPath}checkPortOpen.conf
server {
    listen ${port};
    ${listenIPv6PortConfig}
    server_name ${domain};
    location /checkPort {
        return 200 'fjkvymb6len';
    }
    location /ip {
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header REMOTE-HOST \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        default_type text/plain;
        return 200 \$proxy_add_x_forwarded_for;
    }
}
EOF
        if ! handleNginx start; then
            rm -f "${nginxConfigPath}checkPortOpen.conf"
            echoContent red " ---> Nginx启动失败，无法检测端口，请检查服务日志及端口占用"
            restorePortCheckCores "${xrayWasRunning}" "${sbWasRunning}"
            return 1
        fi
        # 检查域名+端口的开放
        checkPortOpenResult=$(curl -s -m 10 "http://${domain}:${port}/checkPort")
        localIP=$(curl -s -m 10 "http://${domain}:${port}/ip")
        rm -f "${nginxConfigPath}checkPortOpen.conf"
        if ! handleNginx stop; then
            echoContent red " ---> 无法停止端口检测服务，退出安装"
            restorePortCheckCores "${xrayWasRunning}" "${sbWasRunning}"
            return 1
        fi
        if [[ "${checkPortOpenResult}" == "fjkvymb6len" ]]; then
            echoContent green " ---> 检测到${port}端口已开放"
        else
            echoContent green " ---> 未检测到${port}端口开放，退出安装"
            if echo "${checkPortOpenResult}" | grep -q "cloudflare"; then
                echoContent yellow " ---> 请关闭云朵后等待三分钟重新尝试"
            else
                if [[ -z "${checkPortOpenResult}" ]]; then
                    echoContent red " ---> 请检查是否有网页防火墙，比如Oracle等云服务商"
                    echoContent red " ---> 检查是否自己安装过nginx并且有配置冲突，可以尝试DD纯净系统后重新尝试"
                else
                    echoContent red " ---> 错误日志：${checkPortOpenResult}，请将此错误日志通过issues提交反馈"
                fi
            fi
            restorePortCheckCores "${xrayWasRunning}" "${sbWasRunning}"
            return 1
        fi
        if ! checkIP "${localIP}"; then
            restorePortCheckCores "${xrayWasRunning}" "${sbWasRunning}"
            return 1
        fi
    fi
}

# 初始化Nginx申请证书配置
initTLSNginxConfig() {
    if ! handleNginx stop; then
        echoContent red " ---> 无法停止Nginx，无法初始化TLS配置"
        return 1
    fi
    echoContent skyBlue "\n进度  $1/${totalProgress} : 初始化Nginx申请证书配置"
    if [[ -n "${currentHost}" && -z "${lastInstallationConfig}" ]]; then
        echo
        read -r -p "读取到上次安装记录，是否使用上次安装时的域名 ？[y/n]:" historyDomainStatus
        if [[ "${historyDomainStatus}" == "y" ]]; then
            domain=${currentHost}
            echoContent yellow "\n ---> 域名: ${domain}"
        else
            echo
            echoContent yellow "请输入要配置的域名 例: www.v2ray-agent.com --->"
            read -r -p "域名:" domain
        fi
    elif [[ -n "${currentHost}" && -n "${lastInstallationConfig}" ]]; then
        domain=${currentHost}
    else
        echo
        echoContent yellow "请输入要配置的域名 例: www.v2ray-agent.com --->"
        read -r -p "域名:" domain
    fi

    if [[ -z ${domain} ]]; then
        echoContent red "  域名不可为空--->"
        domain=
        initTLSNginxConfig 3 || return 1
    elif ! [[ "${domain}" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$ ]]; then
        echoContent red "  域名格式不合法 (仅允许字母、数字、点与连字符): ${domain}"
        domain=
        initTLSNginxConfig 3 || return 1
    else
        domain=$(echo "${domain}" | tr '[:upper:]' '[:lower:]')
        dnsTLSDomain=$(echo "${domain}" | awk -F "." '{$1="";print $0}' | sed 's/^[[:space:]]*//' | sed 's/ /./g')
        if [[ "${selectCoreType}" == "1" ]] && xraySelectionNeedsCustomPort "${selectCustomInstallType}"; then
            customPortFunction || return 1
        fi
        # 修改配置
        if ! handleNginx stop; then
            echoContent red " ---> 无法停止Nginx，无法继续初始化TLS配置"
            return 1
        fi
    fi
}

# 删除nginx默认的配置
removeNginxDefaultConf() {
    if [[ -f ${nginxConfigPath}default.conf ]]; then
        if [[ "$(grep -c "server_name" <${nginxConfigPath}default.conf)" == "1" ]] && [[ "$(grep -c "server_name  localhost;" <${nginxConfigPath}default.conf)" == "1" ]]; then
            echoContent green " ---> 删除Nginx默认配置"
            rm -rf "${nginxConfigPath}default.conf" >/dev/null 2>&1
        fi
    fi
}
# 增大server_name哈希桶，避免较新版本Nginx因域名较长或较多而启动失败
ensureNginxServerNamesHashBucketSize() {
    local nginxMainConf=/etc/nginx/nginx.conf
    local nginxHashConf=${nginxConfigPath}00-server-names-hash.conf

    # 主配置或已包含的配置中已有设置时，不重复写入，避免重复指令报错。
    if [[ -f "${nginxMainConf}" ]] && grep -Eq '^[[:space:]]*server_names_hash_bucket_size[[:space:]]+' "${nginxMainConf}"; then
        return 0
    fi
    if [[ -d "${nginxConfigPath}" ]] && grep -RqsE '^[[:space:]]*server_names_hash_bucket_size[[:space:]]+' "${nginxConfigPath}"; then
        return 0
    fi

    # These are the standard directories included from nginx's http context.
    # Panel-managed vhost directories may include files in a server context.
    if [[ "${nginxConfigPath}" == "/etc/nginx/conf.d/" || "${nginxConfigPath}" == "/etc/nginx/http.d/" ]] && [[ -d "${nginxConfigPath}" ]]; then
        printf '%s\n' 'server_names_hash_bucket_size 64;' >"${nginxHashConf}"
    fi
}
# 修改nginx重定向配置
updateRedirectNginxConf() {
    ensureNginxServerNamesHashBucketSize
    local redirectDomain=
    redirectDomain=${domain}:${port}

    local nginxH2Conf=
    nginxH2Conf="listen 127.0.0.1:31302 http2 so_keepalive=on proxy_protocol;"
    nginxVersion=$(nginx -v 2>&1)

    if echo "${nginxVersion}" | grep -q "1.25" && [[ $(echo "${nginxVersion}" | awk -F "[.]" '{print $3}') -gt 0 ]] || [[ $(echo "${nginxVersion}" | awk -F "[.]" '{print $2}') -gt 25 ]]; then
        nginxH2Conf="listen 127.0.0.1:31302 so_keepalive=on proxy_protocol;http2 on;"
    fi

    cat <<EOF >${nginxConfigPath}alone.conf
    server {
    		listen 127.0.0.1:31300;
    		server_name _;
    		return 403;
    }
EOF

    if echo "${selectCustomInstallType}" | grep -qE ",2,|,5," || [[ -z "${selectCustomInstallType}" ]]; then

        cat <<EOF >>${nginxConfigPath}alone.conf
server {
	${nginxH2Conf}
	server_name ${domain};
	root ${nginxStaticPath};

    set_real_ip_from 127.0.0.1;
    real_ip_header proxy_protocol;

	client_header_timeout 1071906480m;
    keepalive_timeout 1071906480m;

    location /${currentPath}grpc {
    	if (\$content_type !~ "application/grpc") {
    		return 404;
    	}
 		client_max_body_size 0;
		grpc_set_header X-Real-IP \$proxy_add_x_forwarded_for;
		client_body_timeout 1071906480m;
		grpc_read_timeout 1071906480m;
		grpc_pass grpc://127.0.0.1:31301;
	}

	location /${currentPath}trojangrpc {
		if (\$content_type !~ "application/grpc") {
            		return 404;
		}
 		client_max_body_size 0;
		grpc_set_header X-Real-IP \$proxy_add_x_forwarded_for;
		client_body_timeout 1071906480m;
		grpc_read_timeout 1071906480m;
		grpc_pass grpc://127.0.0.1:31304;
	}
	location / {
    }
}
EOF
    elif echo "${selectCustomInstallType}" | grep -q ",5," || [[ -z "${selectCustomInstallType}" ]]; then
        cat <<EOF >>${nginxConfigPath}alone.conf
server {
	${nginxH2Conf}

	set_real_ip_from 127.0.0.1;
    real_ip_header proxy_protocol;

	server_name ${domain};
	root ${nginxStaticPath};

	location /${currentPath}grpc {
		client_max_body_size 0;
		keepalive_requests 4294967296;
		client_body_timeout 1071906480m;
 		send_timeout 1071906480m;
 		lingering_close always;
 		grpc_read_timeout 1071906480m;
 		grpc_send_timeout 1071906480m;
		grpc_pass grpc://127.0.0.1:31301;
	}
	location / {
    }
}
EOF

    elif echo "${selectCustomInstallType}" | grep -q ",2," || [[ -z "${selectCustomInstallType}" ]]; then
        cat <<EOF >>${nginxConfigPath}alone.conf
server {
	${nginxH2Conf}

	set_real_ip_from 127.0.0.1;
    real_ip_header proxy_protocol;

    server_name ${domain};
	root ${nginxStaticPath};

	location /${currentPath}trojangrpc {
		client_max_body_size 0;
		# keepalive_time 1071906480m;
		keepalive_requests 4294967296;
		client_body_timeout 1071906480m;
 		send_timeout 1071906480m;
 		lingering_close always;
 		grpc_read_timeout 1071906480m;
 		grpc_send_timeout 1071906480m;
		grpc_pass grpc://127.0.0.1:31301;
	}
	location / {
    }
}
EOF
    else

        cat <<EOF >>${nginxConfigPath}alone.conf
server {
	${nginxH2Conf}

	set_real_ip_from 127.0.0.1;
    real_ip_header proxy_protocol;

	server_name ${domain};
	root ${nginxStaticPath};

	location / {
	}
}
EOF
    fi

    cat <<EOF >>${nginxConfigPath}alone.conf
server {
	listen 127.0.0.1:31300 proxy_protocol;
	server_name ${domain};

	set_real_ip_from 127.0.0.1;
	real_ip_header proxy_protocol;

	root ${nginxStaticPath};
	location / {
	}
}
EOF
    handleNginx stop
}
# singbox Nginx config
singBoxNginxConfig() {
    ensureNginxServerNamesHashBucketSize
    local type=$1
    local port=$2

    local nginxH2Conf=
    nginxH2Conf="listen ${port} http2 so_keepalive=on ssl;"
    nginxVersion=$(nginx -v 2>&1)

    local singBoxNginxSSL=
    singBoxNginxSSL="ssl_certificate /etc/v2ray-agent/tls/${domain}.crt;ssl_certificate_key /etc/v2ray-agent/tls/${domain}.key;"

    if echo "${nginxVersion}" | grep -q "1.25" && [[ $(echo "${nginxVersion}" | awk -F "[.]" '{print $3}') -gt 0 ]] || [[ $(echo "${nginxVersion}" | awk -F "[.]" '{print $2}') -gt 25 ]]; then
        nginxH2Conf="listen ${port} so_keepalive=on ssl;http2 on;"
    fi

    if echo "${selectCustomInstallType}" | grep -q ",11," || [[ "$1" == "all" ]]; then
        cat <<EOF >>${nginxConfigPath}sing_box_VMess_HTTPUpgrade.conf
server {
	${nginxH2Conf}

	server_name ${domain};
	root ${nginxStaticPath};
    ${singBoxNginxSSL}

    ssl_protocols              TLSv1.2 TLSv1.3;
    ssl_ciphers                TLS13_AES_128_GCM_SHA256:TLS13_AES_256_GCM_SHA384:TLS13_CHACHA20_POLY1305_SHA256:ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305;
    ssl_prefer_server_ciphers  on;

    resolver                   1.1.1.1 valid=60s;
    resolver_timeout           2s;
    client_max_body_size 100m;

    location /${currentPath} {
    	if (\$http_upgrade != "websocket") {
            return 444;
        }

        proxy_pass                          http://127.0.0.1:31306;
        proxy_http_version                  1.1;
        proxy_set_header Upgrade            \$http_upgrade;
        proxy_set_header Connection         "upgrade";
        proxy_set_header X-Real-IP          \$remote_addr;
        proxy_set_header X-Forwarded-For    \$proxy_add_x_forwarded_for;
        proxy_set_header Host               \$host;
        proxy_redirect                      off;
	}
}
EOF
    fi
}

# 检查ip
checkIP() {
    echoContent skyBlue "\n ---> 检查域名ip中"
    local localIP=$1

    if [[ -z ${localIP} ]] || ! echo "${localIP}" | sed '1{s/[^(]*(//;s/).*//;q}' | grep -q '\.' && ! echo "${localIP}" | sed '1{s/[^(]*(//;s/).*//;q}' | grep -q ':'; then
        echoContent red "\n ---> 未检测到当前域名的ip"
        echoContent skyBlue " ---> 请依次进行下列检查"
        echoContent yellow " --->  1.检查域名是否书写正确"
        echoContent yellow " --->  2.检查域名dns解析是否正确"
        echoContent yellow " --->  3.如解析正确，请等待dns生效，预计三分钟内生效"
        echoContent yellow " --->  4.如报Nginx启动问题，请手动启动nginx查看错误，如自己无法处理请提issues"
        echo
        echoContent skyBlue " ---> 如以上设置都正确，请重新安装纯净系统后再次尝试"

        if [[ -n ${localIP} ]]; then
            echoContent yellow " ---> 检测返回值异常，建议手动卸载nginx后重新执行脚本"
            echoContent red " ---> 异常结果：${localIP}"
        fi
        return 1
    else
        if echo "${localIP}" | awk -F "[,]" '{print $2}' | grep -q "." || echo "${localIP}" | awk -F "[,]" '{print $2}' | grep -q ":"; then
            echoContent red "\n ---> 检测到多个ip，请确认是否关闭cloudflare的云朵"
            echoContent yellow " ---> 关闭云朵后等待三分钟后重试"
            echoContent yellow " ---> 检测到的ip如下:[${localIP}]"
            return 1
        fi
        echoContent green " ---> 检查当前域名IP正确"
    fi
}
# 自定义email
customSSLEmail() {
    if echo "$1" | grep -q "validate email"; then
        read -r -p "是否重新输入邮箱地址[y/n]:" sslEmailStatus
        if [[ "${sslEmailStatus}" == "y" ]]; then
            sed '/ACCOUNT_EMAIL/d' /root/.acme.sh/account.conf >/root/.acme.sh/account.conf_tmp && mv /root/.acme.sh/account.conf_tmp /root/.acme.sh/account.conf
        else
            exit 0
        fi
    fi

    if [[ -d "/root/.acme.sh" && -f "/root/.acme.sh/account.conf" ]]; then
        if ! grep -q "ACCOUNT_EMAIL" <"/root/.acme.sh/account.conf" && ! echo "${sslType}" | grep -q "letsencrypt"; then
            read -r -p "请输入邮箱地址:" sslEmail
            if echo "${sslEmail}" | grep -q "@"; then
                echo "ACCOUNT_EMAIL='${sslEmail}'" >>/root/.acme.sh/account.conf
                echoContent green " ---> 添加完毕"
            else
                echoContent yellow "请重新输入正确的邮箱格式[例: username@example.com]"
                customSSLEmail
            fi
        fi
    fi

}
# DNS API申请证书
switchDNSAPI() {
    read -r -p "是否使用DNS API申请证书[支持NAT]？[y/n]:" dnsAPIStatus
    if [[ "${dnsAPIStatus}" == "y" ]]; then
        echoContent red "\n=============================================================="
        echoContent yellow "1.cloudflare[默认]"
        echoContent yellow "2.aliyun"
        echoContent red "=============================================================="
        read -r -p "请选择[回车]使用默认:" selectDNSAPIType
        case ${selectDNSAPIType} in
        1)
            dnsAPIType="cloudflare"
            ;;
        2)
            dnsAPIType="aliyun"
            ;;
        *)
            dnsAPIType="cloudflare"
            ;;
        esac
        initDNSAPIConfig "${dnsAPIType}"
    fi
}
# 初始化dns配置
initDNSAPIConfig() {
    if [[ "$1" == "cloudflare" ]]; then
        echoContent yellow "\n CF_Token参考配置教程：https://www.v2ray-agent.com/archives/1701160377972\n"
        read -r -p "请输入API Token:" cfAPIToken
        if [[ -z "${cfAPIToken}" ]]; then
            echoContent red " ---> 输入为空，请重新输入"
            initDNSAPIConfig "$1"
        else
            echo
            if ! echo "${dnsTLSDomain}" | grep -q "\." || [[ -z $(echo "${dnsTLSDomain}" | awk -F "[.]" '{print $1}') ]]; then
                echoContent green " ---> 不支持此域名申请通配符证书，建议使用此格式[xx.xx.xx]"
                exit 0
            fi
            read -r -p "是否使用*.${dnsTLSDomain}进行API申请通配符证书？[y/n]:" dnsAPIStatus
        fi
    elif [[ "$1" == "aliyun" ]]; then
        read -r -p "请输入Ali Key:" aliKey
        read -r -p "请输入Ali Secret:" aliSecret
        if [[ -z "${aliKey}" || -z "${aliSecret}" ]]; then
            echoContent red " ---> 输入为空，请重新输入"
            initDNSAPIConfig "$1"
        else
            echo
            if ! echo "${dnsTLSDomain}" | grep -q "\." || [[ -z $(echo "${dnsTLSDomain}" | awk -F "[.]" '{print $1}') ]]; then
                echoContent green " ---> 不支持此域名申请通配符证书，建议使用此格式[xx.xx.xx]"
                exit 0
            fi
            read -r -p "是否使用*.${dnsTLSDomain}进行API申请通配符证书？[y/n]:" dnsAPIStatus
        fi
    fi
}
# 选择ssl安装类型
switchSSLType() {
    if [[ -z "${sslType}" ]]; then
        echoContent red "\n=============================================================="
        echoContent yellow "1.letsencrypt[默认]"
        echoContent yellow "2.zerossl"
        echoContent yellow "3.buypass[不支持DNS申请]"
        echoContent red "=============================================================="
        read -r -p "请选择[回车]使用默认:" selectSSLType
        case ${selectSSLType} in
        1)
            sslType="letsencrypt"
            ;;
        2)
            sslType="zerossl"
            ;;
        3)
            sslType="buypass"
            ;;
        *)
            sslType="letsencrypt"
            ;;
        esac
        if [[ -n "${dnsAPIType}" && "${sslType}" == "buypass" ]]; then
            echoContent red " ---> buypass不支持API申请证书"
            exit 0
        fi
        echo "${sslType}" >/etc/v2ray-agent/tls/ssl_type
    fi
}

# 选择acme安装证书方式
selectAcmeInstallSSL() {
    acmeInstallSSL

    readAcmeTLS
}

# 安装SSL证书
acmeInstallSSL() {
    local dnsAPIDomain="${tlsDomain}"
    local -a dnsAPIExtraDomain=(-d "${dnsTLSDomain}")
    local -a sslOptions=()
    [[ "${ipType}" != 6 ]] || sslOptions+=(--listen-v6)
    if [[ "${dnsAPIStatus}" == "y" ]]; then
        dnsAPIDomain="*.${dnsTLSDomain}"
    else
        # 用户选择不使用通配符时，只为自己输入的子域申请证书，
        # 避免脚本追加根域 -d ${dnsTLSDomain} 导致根域不属于自己（例如 dpdns.org 等公共后缀）时签发失败
        dnsAPIExtraDomain=()
    fi

    if [[ "${dnsAPIType}" == "cloudflare" ]]; then
        echoContent green " ---> DNS API 生成证书中"
        sudo CF_Token="${cfAPIToken}" "$HOME/.acme.sh/acme.sh" --issue -d "${dnsAPIDomain}" "${dnsAPIExtraDomain[@]}" --dns dns_cf -k ec-384 --server "${sslType}" "${sslOptions[@]}" 2>&1 | tee -a /etc/v2ray-agent/tls/acme.log >/dev/null
    elif [[ "${dnsAPIType}" == "aliyun" ]]; then
        echoContent green " --->  DNS API 生成证书中"
        sudo Ali_Key="${aliKey}" Ali_Secret="${aliSecret}" "$HOME/.acme.sh/acme.sh" --issue -d "${dnsAPIDomain}" "${dnsAPIExtraDomain[@]}" --dns dns_ali -k ec-384 --server "${sslType}" "${sslOptions[@]}" 2>&1 | tee -a /etc/v2ray-agent/tls/acme.log >/dev/null
    else
        echoContent green " ---> 生成证书中"
        sudo "$HOME/.acme.sh/acme.sh" --issue -d "${tlsDomain}" --standalone -k ec-384 --server "${sslType}" "${sslOptions[@]}" 2>&1 | tee -a /etc/v2ray-agent/tls/acme.log >/dev/null
    fi
}
# 自定义端口
customPortFunction() {
    if [[ "${goldenTrioPreset}" == "true" ]]; then
        port=8443
        if [[ "${port}" == "${xrayVLESSRealityPort}" || "${port}" == "${currentPort}" ]]; then
            handleXray stop >/dev/null 2>&1
        fi
        allowPort "${port}"
        echoContent yellow "\n ---> [黄金3件套] VLESS+TLS_Vision 自动分配端口: TCP ${port}"
        if [[ -z "${btDomain}" ]]; then
            checkDNSIP "${domain}"
            removeNginxDefaultConf
            checkPortOpen "${port}" "${domain}" || return 1
        fi
        return 0
    fi
    local historyCustomPortStatus=
    if [[ -n "${customPort}" || -n "${currentPort}" ]]; then
        echo
        if [[ -z "${lastInstallationConfig}" ]]; then
            read -r -p "读取到上次安装时的端口，是否使用上次安装时的端口？[y/n]:" historyCustomPortStatus
            if [[ "${historyCustomPortStatus}" == "y" ]]; then
                port=${currentPort}
                echoContent yellow "\n ---> 端口: ${port}"
            fi
        elif [[ -n "${lastInstallationConfig}" ]]; then
            port=${currentPort}
        fi
    fi
    if [[ -z "${currentPort}" ]] || [[ "${historyCustomPortStatus}" != "y" ]]; then
        echo
        if [[ -n "${btDomain}" ]]; then
            echoContent yellow "请输入端口[不可与BT Panel/1Panel端口相同，回车随机]"
            read -r -p "端口:" port
            if [[ -z "${port}" ]]; then
                port=$((RANDOM % 20001 + 10000))
            fi
        else
            echo
            echoContent yellow "请输入端口[默认: 443]，可自定义端口[回车使用默认]"
            read -r -p "端口:" port
            if [[ -z "${port}" ]]; then
                port=443
            fi
            if [[ "${port}" == "${xrayVLESSRealityPort}" ]]; then
                handleXray stop
            fi
        fi

        if [[ -n "${port}" ]]; then
            if ((port >= 1 && port <= 65535)); then
                allowPort "${port}"
                echoContent yellow "\n ---> 端口: ${port}"
                if [[ -z "${btDomain}" ]]; then
                    checkDNSIP "${domain}"
                    removeNginxDefaultConf
                    checkPortOpen "${port}" "${domain}" || return 1
                fi
            else
                echoContent red " ---> 端口输入错误"
                exit 0
            fi
        else
            echoContent red " ---> 端口不可为空"
            exit 0
        fi
    fi
}

# 检测端口是否占用
checkPort() {
    if [[ -n "$1" ]] && lsof -i "tcp:$1" | grep -q LISTEN; then
        echoContent red "\n ---> $1端口被占用，请手动关闭后安装\n"
        lsof -i "tcp:$1" | grep LISTEN
        return 1
    fi
}

# 安装TLS
installTLS() {
    echoContent skyBlue "\n进度  $1/${totalProgress} : 申请TLS证书\n"
    readAcmeTLS
    local tlsDomain=${domain}

    # 安装tls
    if [[ -f "/etc/v2ray-agent/tls/${tlsDomain}.crt" && -f "/etc/v2ray-agent/tls/${tlsDomain}.key" && -n $(cat "/etc/v2ray-agent/tls/${tlsDomain}.crt") ]] || [[ -d "$HOME/.acme.sh/${tlsDomain}_ecc" && -f "$HOME/.acme.sh/${tlsDomain}_ecc/${tlsDomain}.key" && -f "$HOME/.acme.sh/${tlsDomain}_ecc/${tlsDomain}.cer" ]] || [[ "${installedDNSAPIStatus}" == "true" ]]; then
        echoContent green " ---> 检测到证书"
        renewalTLS

        if [[ -z $(find /etc/v2ray-agent/tls/ -name "${tlsDomain}.crt") ]] || [[ -z $(find /etc/v2ray-agent/tls/ -name "${tlsDomain}.key") ]] || [[ -z $(cat "/etc/v2ray-agent/tls/${tlsDomain}.crt") ]]; then
            if [[ "${installedDNSAPIStatus}" == "true" ]]; then
                sudo "$HOME/.acme.sh/acme.sh" --installcert -d "*.${dnsTLSDomain}" --fullchainpath "/etc/v2ray-agent/tls/${tlsDomain}.crt" --keypath "/etc/v2ray-agent/tls/${tlsDomain}.key" --ecc >/dev/null
            else
                sudo "$HOME/.acme.sh/acme.sh" --installcert -d "${tlsDomain}" --fullchainpath "/etc/v2ray-agent/tls/${tlsDomain}.crt" --keypath "/etc/v2ray-agent/tls/${tlsDomain}.key" --ecc >/dev/null
            fi

        else
            if [[ -d "$HOME/.acme.sh/${tlsDomain}_ecc" && -f "$HOME/.acme.sh/${tlsDomain}_ecc/${tlsDomain}.key" && -f "$HOME/.acme.sh/${tlsDomain}_ecc/${tlsDomain}.cer" ]] || [[ "${installedDNSAPIStatus}" == "true" ]]; then
                if [[ -z "${lastInstallationConfig}" ]]; then
                    echoContent yellow " ---> 如未过期或者自定义证书请选择[n]\n"
                    read -r -p "是否重新安装？[y/n]:" reInstallStatus
                    if [[ "${reInstallStatus}" == "y" ]]; then
                        rm -rf /etc/v2ray-agent/tls/*
                        installTLS "$1"
                        return $?
                    fi
                fi
            fi
        fi

    elif [[ -d "$HOME/.acme.sh" ]] && [[ ! -f "$HOME/.acme.sh/${tlsDomain}_ecc/${tlsDomain}.cer" || ! -f "$HOME/.acme.sh/${tlsDomain}_ecc/${tlsDomain}.key" ]]; then
        switchDNSAPI
        if [[ -z "${dnsAPIType}" ]]; then
            echoContent yellow "\n ---> 不采用API申请证书"
            echoContent green " ---> 安装TLS证书，需要依赖80端口"
            allowPort 80
        fi

        switchSSLType
        customSSLEmail
        selectAcmeInstallSSL

        if [[ "${installedDNSAPIStatus}" == "true" ]]; then
            sudo "$HOME/.acme.sh/acme.sh" --installcert -d "*.${dnsTLSDomain}" --fullchainpath "/etc/v2ray-agent/tls/${tlsDomain}.crt" --keypath "/etc/v2ray-agent/tls/${tlsDomain}.key" --ecc >/dev/null
        else
            sudo "$HOME/.acme.sh/acme.sh" --installcert -d "${tlsDomain}" --fullchainpath "/etc/v2ray-agent/tls/${tlsDomain}.crt" --keypath "/etc/v2ray-agent/tls/${tlsDomain}.key" --ecc >/dev/null
        fi

        if [[ ! -f "/etc/v2ray-agent/tls/${tlsDomain}.crt" || ! -f "/etc/v2ray-agent/tls/${tlsDomain}.key" ]] || [[ -z $(cat "/etc/v2ray-agent/tls/${tlsDomain}.key") || -z $(cat "/etc/v2ray-agent/tls/${tlsDomain}.crt") ]]; then
            tail -n 10 /etc/v2ray-agent/tls/acme.log
            if [[ ${installTLSCount} == "1" ]]; then
                echoContent red " ---> TLS安装失败，请检查acme日志"
                return 1
            fi

            installTLSCount=1
            echo

            if tail -n 10 /etc/v2ray-agent/tls/acme.log | grep -q "Could not validate email address as valid"; then
                echoContent red " ---> 邮箱无法通过SSL厂商验证，请重新输入"
                echo
                customSSLEmail "validate email"
                installTLS "$1"
                return $?
            else
                installTLS "$1"
                return $?
            fi
        fi

        echoContent green " ---> TLS生成成功"
    else
        echoContent yellow " ---> 未安装acme.sh"
        return 1
    fi
}

# 初始化随机字符串
initRandomPath() {
    local chars="abcdefghijklmnopqrtuxyz"
    local initCustomPath=
    for i in {1..4}; do
        echo "${i}" >/dev/null
        initCustomPath+="${chars:RANDOM%${#chars}:1}"
    done
    customPath=${initCustomPath}
}

# 自定义/随机路径
randomPathFunction() {
    if [[ -n $1 ]]; then
        echoContent skyBlue "\n进度  $1/${totalProgress} : 生成随机路径"
    else
        echoContent skyBlue "生成随机路径"
    fi

    if [[ -n "${currentPath}" && -z "${lastInstallationConfig}" ]]; then
        echo
        read -r -p "读取到上次安装记录，是否使用上次安装时的path路径 ？[y/n]:" historyPathStatus
        echo
    elif [[ -n "${currentPath}" && -n "${lastInstallationConfig}" ]]; then
        historyPathStatus="y"
    fi

    if [[ "${historyPathStatus}" == "y" ]]; then
        customPath=${currentPath}
        echoContent green " ---> 使用成功\n"
    else
        echoContent yellow "请输入自定义路径[例: alone]，仅支持字母/数字/._-，不需要斜杠，[回车]随机路径"
        read -r -p '路径:' customPath
        if [[ -z "${customPath}" ]]; then
            initRandomPath
            currentPath=${customPath}
        elif ! [[ "${customPath}" =~ ^[A-Za-z0-9._-]+$ ]]; then
            echo
            echoContent red " ---> 自定义path格式不合法，仅允许字母、数字、点、下划线和连字符"
            randomPathFunction "$1"
            return 0
        else
            if [[ "${customPath: -2}" == "ws" ]]; then
                echo
                echoContent red " ---> 自定义path结尾不可用ws结尾，否则无法区分分流路径"
                randomPathFunction "$1"
                return 0
            else
                currentPath=${customPath}
            fi
        fi
    fi
    echoContent yellow "\n path:${currentPath}"
    echoContent skyBlue "\n----------------------------"
}
# 随机数
randomNum() {
    if [[ "${release}" == "alpine" ]]; then
        local ranNum=
        ranNum="$(shuf -i "$1"-"$2" -n 1)"
        echo "${ranNum}"
    else
        echo $((RANDOM % $2 + $1))
    fi
}
# Nginx伪装博客
nginxBlog() {
    if [[ -n "$1" ]]; then
        echoContent skyBlue "\n进度 $1/${totalProgress} : 添加伪装站点"
    else
        echoContent yellow "\n开始添加伪装站点"
    fi

    if [[ -d "${nginxStaticPath}" && -f "${nginxStaticPath}/check" ]]; then
        echo
        if [[ -z "${lastInstallationConfig}" ]]; then
            read -r -p "检测到安装伪装站点，是否需要重新安装[y/n]:" nginxBlogInstallStatus
        else
            nginxBlogInstallStatus="n"
        fi

        if [[ "${nginxBlogInstallStatus}" == "y" ]]; then
            if [[ -n "${nginxStaticPath}" && "${nginxStaticPath}" != "/" && -d "${nginxStaticPath}" ]]; then
                rm -rf "${nginxStaticPath}"*
            fi
            #  randomNum=$((RANDOM % 6 + 1))
            randomNum=$(randomNum 1 9)
            if [[ "${release}" == "alpine" ]]; then
                wget -q -P "${nginxStaticPath}" "https://raw.githubusercontent.com/BG666888/v2ray-agent/master/fodder/blog/unable/html${randomNum}.zip"
            else
                wget -q "${wgetShowProgressStatus}" -P "${nginxStaticPath}" "https://raw.githubusercontent.com/BG666888/v2ray-agent/master/fodder/blog/unable/html${randomNum}.zip"
            fi

            unzip -o "${nginxStaticPath}html${randomNum}.zip" -d "${nginxStaticPath}" >/dev/null
            rm -f "${nginxStaticPath}html${randomNum}.zip"*
            echoContent green " ---> 添加伪装站点成功"
        fi
    else
        randomNum=$(randomNum 1 9)
        #        randomNum=$((RANDOM % 6 + 1))
        if [[ -n "${nginxStaticPath}" && "${nginxStaticPath}" != "/" && -d "${nginxStaticPath}" ]]; then
            rm -rf "${nginxStaticPath}"*
        fi

        if [[ "${release}" == "alpine" ]]; then
            wget -q -P "${nginxStaticPath}" "https://raw.githubusercontent.com/BG666888/v2ray-agent/master/fodder/blog/unable/html${randomNum}.zip"
        else
            wget -q "${wgetShowProgressStatus}" -P "${nginxStaticPath}" "https://raw.githubusercontent.com/BG666888/v2ray-agent/master/fodder/blog/unable/html${randomNum}.zip"
        fi

        unzip -o "${nginxStaticPath}html${randomNum}.zip" -d "${nginxStaticPath}" >/dev/null
        rm -f "${nginxStaticPath}html${randomNum}.zip"*
        echoContent green " ---> 添加伪装站点成功"
    fi

}

# 修改http_port_t端口
updateSELinuxHTTPPortT() {

    $(find /usr/bin /usr/sbin | grep -w journalctl) -xe >/etc/v2ray-agent/nginx_error.log 2>&1

    if find /usr/bin /usr/sbin | grep -q -w semanage && find /usr/bin /usr/sbin | grep -q -w getenforce && grep -E "31300|31302" </etc/v2ray-agent/nginx_error.log | grep -q "Permission denied"; then
        echoContent red " ---> 检查SELinux端口是否开放"
        if ! $(find /usr/bin /usr/sbin | grep -w semanage) port -l | grep http_port | grep -q 31300; then
            $(find /usr/bin /usr/sbin | grep -w semanage) port -a -t http_port_t -p tcp 31300
            echoContent green " ---> http_port_t 31300 端口开放成功"
        fi

        if ! $(find /usr/bin /usr/sbin | grep -w semanage) port -l | grep http_port | grep -q 31302; then
            $(find /usr/bin /usr/sbin | grep -w semanage) port -a -t http_port_t -p tcp 31302
            echoContent green " ---> http_port_t 31302 端口开放成功"
        fi
        return 0

    else
        return 1
    fi
}

# 检查Nginx服务是否运行
isNginxRunning() {
    if [[ "${release}" == "alpine" ]]; then
        rc-service nginx status >/dev/null 2>&1
    else
        systemctl is-active --quiet nginx
    fi
}

# 操作Nginx
handleNginx() {
    local -a nginxStart nginxStop nginxStatus
    if [[ "${release}" == "alpine" ]]; then
        nginxStart=(rc-service nginx start)
        nginxStop=(rc-service nginx stop)
        nginxStatus=(rc-service nginx status)
    else
        nginxStart=(systemctl start nginx)
        nginxStop=(systemctl stop nginx)
        nginxStatus=(systemctl is-active --quiet nginx)
    fi

    if [[ "$1" == "start" ]]; then
        if echo "${selectCustomInstallType}" | grep -qwE ",7,|,8,|,7,8,"; then
            return 0
        fi
        if "${nginxStatus[@]}" >/dev/null 2>&1; then
            return 0
        fi

        local startResult=0
        "${nginxStart[@]}" 2>/etc/v2ray-agent/nginx_error.log || startResult=$?
        if [[ "${startResult}" -ne 0 ]] || ! "${nginxStatus[@]}" >/dev/null 2>&1; then
            if [[ "${release}" != "alpine" ]] && updateSELinuxHTTPPortT; then
                startResult=0
                "${nginxStart[@]}" 2>/etc/v2ray-agent/nginx_error.log || startResult=$?
            fi
            if [[ "${startResult}" -ne 0 ]] || ! "${nginxStatus[@]}" >/dev/null 2>&1; then
                echoContent red " ---> Nginx启动失败，请检查服务日志及端口占用"
                cat /etc/v2ray-agent/nginx_error.log
                nginx -t || true
                return 1
            fi
        fi
        echoContent green " ---> Nginx启动成功"
    elif [[ "$1" == "stop" ]]; then
        if ! "${nginxStatus[@]}" >/dev/null 2>&1; then
            return 0
        fi
        if ! "${nginxStop[@]}"; then
            echoContent red " ---> Nginx关闭失败，请检查宿主机服务状态"
            return 1
        fi
        if "${nginxStatus[@]}" >/dev/null 2>&1; then
            echoContent red " ---> Nginx仍在运行，请检查宿主机服务状态"
            return 1
        fi
        echoContent green " ---> Nginx关闭成功"
    else
        return 2
    fi
}

# 定时任务更新tls证书
installCronTLS() {
    if [[ -z "${btDomain}" ]]; then
        echoContent skyBlue "\n进度 $1/${totalProgress} : 添加定时维护证书"
        crontab -l 2>/dev/null >/etc/v2ray-agent/backup_crontab.cron || true
        local historyCrontab
        historyCrontab=$(sed '/v2ray-agent/d;/acme.sh/d' /etc/v2ray-agent/backup_crontab.cron)
        echo "${historyCrontab}" >/etc/v2ray-agent/backup_crontab.cron
        echo "30 1 * * * /bin/bash /etc/v2ray-agent/install.sh RenewTLS >> /etc/v2ray-agent/crontab_tls.log 2>&1" >>/etc/v2ray-agent/backup_crontab.cron
        crontab /etc/v2ray-agent/backup_crontab.cron
        echoContent green "\n ---> 添加定时维护证书成功"
    fi
}
# 定时任务更新geo文件
installCronUpdateGeo() {
    if [[ "${coreInstallType}" == "1" ]]; then
        if crontab -l 2>/dev/null | grep -q "UpdateGeo"; then
            echoContent red "\n ---> 已添加自动更新定时任务，请不要重复添加"
            return 0
        fi
        echoContent skyBlue "\n进度 1/1 : 添加定时更新geo文件"
        crontab -l 2>/dev/null >/etc/v2ray-agent/backup_crontab.cron || true
        echo "35 1 * * * /bin/bash /etc/v2ray-agent/install.sh UpdateGeo >> /etc/v2ray-agent/crontab_tls.log 2>&1" >>/etc/v2ray-agent/backup_crontab.cron
        crontab /etc/v2ray-agent/backup_crontab.cron
        echoContent green "\n ---> 添加定时更新geo文件成功"
    fi
}

# 更新证书
renewalTLS() {
    if [[ "${currentInstallProtocolType}" == ",20," ]]; then
        echoContent yellow " ---> 仅安装 SOCKS5 入站，请通过 Socks5 入站菜单管理配置"
        return 1
    fi

    if [[ -n $1 ]]; then
        echoContent skyBlue "\n进度  $1/1 : 更新证书"
    fi
    local domain=${currentHost}
    if [[ -z "${currentHost}" && -n "${tlsDomain}" ]]; then
        domain=${tlsDomain}
    fi
    readAcmeTLS

    local acmeCertPath=
    local acmeInstallDomain="${domain}"
    if [[ -s "$HOME/.acme.sh/${domain}_ecc/${domain}.cer" && -s "$HOME/.acme.sh/${domain}_ecc/${domain}.key" ]]; then
        acmeCertPath="$HOME/.acme.sh/${domain}_ecc/${domain}.cer"
    elif [[ "${installedDNSAPIStatus}" == "true" ]]; then
        acmeCertPath=$(compgen -G "$HOME/.acme.sh/*${dnsTLSDomain}_ecc/*${dnsTLSDomain}.cer" | head -n 1)
        acmeInstallDomain="*.${dnsTLSDomain}"
    fi

    if [[ -z "${acmeCertPath}" || ! -s "${acmeCertPath}" ]]; then
        if [[ -s "/etc/v2ray-agent/tls/${domain}.crt" && -s "/etc/v2ray-agent/tls/${domain}.key" ]]; then
            echoContent yellow " ---> 检测到使用自定义证书，无法执行renew操作。"
        else
            echoContent red " ---> 未安装"
        fi
        return 0
    fi

    local certPath="/etc/v2ray-agent/tls/${domain}.crt"
    if [[ ! -s "${certPath}" ]]; then
        certPath=${acmeCertPath}
    fi

    local notAfter
    if ! notAfter=$(openssl x509 -in "${certPath}" -noout -enddate 2>/dev/null); then
        echoContent red " ---> 无法读取证书真实到期时间"
        return 1
    fi
    notAfter=${notAfter#notAfter=}
    if [[ -z "${notAfter}" ]]; then
        echoContent red " ---> 无法解析证书真实到期时间"
        return 1
    fi

    local expiryTime
    if ! expiryTime=$(date +%s -d "${notAfter}" 2>/dev/null); then
        echoContent red " ---> 无法解析证书真实到期时间"
        return 1
    fi
    local currentTime
    currentTime=$(date +%s)
    local remainingSeconds=$((expiryTime - currentTime))
    local remainingDays
    local tlsStatus
    if ((remainingSeconds <= 0)); then
        remainingDays=0
        tlsStatus="已过期"
    else
        remainingDays=$(((remainingSeconds + 86399) / 86400))
        tlsStatus=${remainingDays}
    fi

    echoContent skyBlue " ---> 证书检查日期:$(date "+%F %H:%M:%S")"
    echoContent skyBlue " ---> 证书真实到期时间:$(date -d @"${expiryTime}" +"%F %H:%M:%S")"
    echoContent skyBlue " ---> 证书剩余天数:${tlsStatus}"

    if ((remainingSeconds > sslRenewalThresholdDays * 86400)); then
        echoContent green " ---> 证书有效"
        return 0
    fi

    echoContent yellow " ---> 证书进入 ${sslRenewalThresholdDays} 天续期窗口，开始更新"
    handleNginx stop || return 1

    if [[ "${coreInstallType}" == "1" ]]; then
        handleXray stop
    elif [[ "${coreInstallType}" == "2" ]]; then
        handleSingBox stop
    fi

    local renewalSuccess=false
    if sudo "$HOME/.acme.sh/acme.sh" --cron --home "$HOME/.acme.sh" &&
        sudo "$HOME/.acme.sh/acme.sh" --installcert -d "${acmeInstallDomain}" --fullchainpath "/etc/v2ray-agent/tls/${domain}.crt" --keypath "/etc/v2ray-agent/tls/${domain}.key" --ecc; then
        local newExpiry
        local newNotAfter
        if newNotAfter=$(openssl x509 -in "/etc/v2ray-agent/tls/${domain}.crt" -noout -enddate 2>/dev/null); then
            newNotAfter=${newNotAfter#notAfter=}
            if newExpiry=$(date +%s -d "${newNotAfter}" 2>/dev/null) && ((newExpiry > currentTime && newExpiry > expiryTime)); then
                renewalSuccess=true
                echoContent green " ---> 证书续期成功，新到期时间:$(date -d @"${newExpiry}" +"%F %H:%M:%S")"
            fi
        fi
    fi

    if [[ "${renewalSuccess}" != "true" ]]; then
        echoContent red " ---> 证书续期失败，下一次定时任务将继续重试"
        if [[ "${coreInstallType}" == "1" ]]; then
            handleXray start
        elif [[ "${coreInstallType}" == "2" ]]; then
            handleSingBox start
        fi
        handleNginx start || return 1
        return 1
    fi

    reloadCore
    handleNginx start || return 1
    return 0
}

# Download and validate the new binary before replacing the installed core.
installCoreRelease() (
    local core=$1 version=$2 coreDir archive binary tmpDir
    local -a wgetArgs=(-q)
    [[ "${version}" =~ ^v[0-9][A-Za-z0-9._-]*$ ]] || {
        echoContent red " ---> 无法读取有效的核心版本，保留当前程序"
        return 1
    }
    coreDir="/etc/v2ray-agent/${core}"
    mkdir -p "${coreDir}" || return 1
    tmpDir=$(mktemp -d "${coreDir}/.release.XXXXXX") || return 1
    trap 'rm -rf "${tmpDir}"' EXIT
    if [[ "${release}" != alpine && -n "${wgetShowProgressStatus}" ]]; then
        wgetArgs+=("${wgetShowProgressStatus}")
    fi
    if [[ "${core}" == sing-box ]]; then
        archive="sing-box-${version#v}${singBoxCoreCPUVendor}"
        wget "${wgetArgs[@]}" -O "${tmpDir}/archive.tar.gz" \
            "https://github.com/SagerNet/sing-box/releases/download/${version}/${archive}.tar.gz" &&
            tar -xzf "${tmpDir}/archive.tar.gz" -C "${tmpDir}" || return 1
        binary="${tmpDir}/${archive}/sing-box"
        [[ -s "${binary}" ]] && chmod 755 "${binary}" && "${binary}" version >/dev/null 2>&1 || return 1
    elif [[ "${core}" == xray ]]; then
        wget "${wgetArgs[@]}" -O "${tmpDir}/archive.zip" \
            "https://github.com/XTLS/Xray-core/releases/download/${version}/${xrayCoreCPUVendor}.zip" &&
            unzip -oq "${tmpDir}/archive.zip" -d "${tmpDir}" || return 1
        binary="${tmpDir}/xray"
        [[ -s "${binary}" ]] && chmod 755 "${binary}" && "${binary}" --version >/dev/null 2>&1 || return 1
    else
        return 1
    fi
    mv -f "${binary}" "${coreDir}/${core}"
)

# 安装 sing-box
installSingBox() {
    readInstallType
    echoContent skyBlue "\n进度  $1/${totalProgress} : 安装sing-box"

    local targetTypeStr="正式版"
    if [[ "${prereleaseStatus}" == "true" ]]; then
        targetTypeStr="预览版"
    fi

    if [[ ! -f "/etc/v2ray-agent/sing-box/sing-box" ]]; then

        if [[ "${prereleaseStatus}" == "true" ]]; then
            version=$(curl -s "https://api.github.com/repos/SagerNet/sing-box/releases?per_page=20" | jq -r '.[]|select(.prerelease==true and .draft==false)|.tag_name' | head -1)
        else
            version=$(curl -s https://api.github.com/repos/SagerNet/sing-box/releases/latest | jq -r .tag_name)
        fi

        echoContent green " ---> 目标类型:${targetTypeStr}，最新版本:${version}"
        [[ -n "${version}" ]] || { echoContent red " ---> 获取 sing-box 目标版本失败"; return 1; }

        installCoreRelease sing-box "${version}" || return 1
        migrateSingBoxConfigs
    else
        local currentSbVer
        currentSbVer="v$(/etc/v2ray-agent/sing-box/sing-box version | grep "sing-box version" | awk '{print $3}')"
        echoContent green " ---> 当前版本:${currentSbVer}"

        if [[ "${prereleaseStatus}" == "true" ]]; then
            version=$(curl -s "https://api.github.com/repos/SagerNet/sing-box/releases?per_page=20" | jq -r '.[]|select(.prerelease==true and .draft==false)|.tag_name' | head -1)
        else
            version=$(curl -s https://api.github.com/repos/SagerNet/sing-box/releases/latest | jq -r .tag_name)
        fi

        echoContent green " ---> 目标类型:${targetTypeStr}，最新版本:${version}"

        if [[ "${3:-}" == "force" ]]; then
            [[ -n "${version}" ]] || { echoContent red " ---> 获取 sing-box 目标版本失败"; return 1; }
            installCoreRelease sing-box "${version}" || return 1
            migrateSingBoxConfigs
        elif [[ -z "${lastInstallationConfig}" ]]; then
            if [[ -n "${version}" && "${currentSbVer}" == "${version}" ]]; then
                echoContent green " ---> sing-box 已是最新版本 (${currentSbVer})，跳过重新安装"
            else
                read -r -p "是否更新、升级？[y/n]:" reInstallSingBoxStatus
                if [[ "${reInstallSingBoxStatus}" == "y" ]]; then
                    [[ -n "${version}" ]] || { echoContent red " ---> 获取 sing-box 目标版本失败"; return 1; }
                    installCoreRelease sing-box "${version}" || return 1
                    migrateSingBoxConfigs
                fi
            fi
        fi
    fi

}

# 检查wget showProgress
checkWgetShowProgress() {
    if [[ "${release}" != "alpine" ]]; then
        if find /usr/bin /usr/sbin | grep -q "/wget" && wget --help | grep -q show-progress; then
            wgetShowProgressStatus="--show-progress"
        fi
    fi
}
# 安装xray
installXray() {
    readInstallType
    local prereleaseStatus=false
    if [[ "$2" == "true" ]]; then
        prereleaseStatus=true
    fi

    echoContent skyBlue "\n进度  $1/${totalProgress} : 安装Xray"

    if [[ ! -f "/etc/v2ray-agent/xray/xray" ]]; then
        if [[ "${prereleaseStatus}" == "true" ]]; then
            version=$(curl -s "https://api.github.com/repos/XTLS/Xray-core/releases?per_page=5" | jq -r ".[]|select (.prerelease==${prereleaseStatus})|.tag_name" | head -1)
        else
            version=$(curl -s https://api.github.com/repos/XTLS/Xray-core/releases/latest | jq -r .tag_name)
        fi
        echoContent green " ---> Xray-core版本:${version}"
        installCoreRelease xray "${version}" || return 1
        updateGeoSite false /etc/v2ray-agent/xray/ || return 1
    elif [[ "${3:-}" == force ]]; then
        if [[ "${prereleaseStatus}" == "true" ]]; then
            version=$(curl -s "https://api.github.com/repos/XTLS/Xray-core/releases?per_page=5" | jq -r ".[]|select (.prerelease==${prereleaseStatus})|.tag_name" | head -1)
        else
            version=$(curl -s https://api.github.com/repos/XTLS/Xray-core/releases/latest | jq -r .tag_name)
        fi

        echoContent green " ---> Xray-core版本:${version}"
        installCoreRelease xray "${version}" || return 1
        updateGeoSite false /etc/v2ray-agent/xray/ || return 1
    else
        if [[ -z "${lastInstallationConfig}" ]]; then
            echoContent green " ---> Xray-core版本:$(/etc/v2ray-agent/xray/xray --version | awk '{print $2}' | head -1)"
            read -r -p "是否更新、升级？[y/n]:" reInstallXrayStatus
            if [[ "${reInstallXrayStatus}" == "y" ]]; then
                installXray "$1" "$2" force || return 1
            fi
        fi
    fi
}

# xray版本管理
xrayVersionManageMenu() {
    echoContent skyBlue "\n========================= Xray-core 管理 ========================="
    if [[ "${coreInstallType}" != "1" ]]; then
        echoContent red " ---> 未检测到 Xray-core 安装目录，请先安装 Xray-core"
        read -r -p "按回车键返回核心服务管理..." _
        coreVersionManageMenu 1
        return 0
    fi
    echoContent yellow "  1. 升级 Xray-core 正式版"
    echoContent yellow "  2. 升级 Xray-core 预览版 (Pre-release)"
    echoContent yellow "  3. 回退 Xray-core 历史版本"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent yellow "  4. 关闭 Xray-core"
    echoContent yellow "  5. 启动 Xray-core"
    echoContent yellow "  6. 重启 Xray-core"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent yellow "  7. 手动更新 GeoSite / GeoIP 规则库"
    echoContent yellow "  8. 设置每日凌晨自动更新 Geo 规则库"
    echoContent yellow "  9. 查看 Xray 运行日志"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent skyBlue "  0. 返回核心服务管理"
    echoContent red "================================================================"
    read -r -p "请选择 [0-9]: " selectXrayType
    if [[ "${selectXrayType}" == "0" || -z "${selectXrayType}" ]]; then
        coreVersionManageMenu 1
        return 0
    elif [[ "${selectXrayType}" == "1" ]]; then
        prereleaseStatus=false
        updateXray
        read -r -p "按回车键返回 Xray-core 管理..." _
        xrayVersionManageMenu 1
    elif [[ "${selectXrayType}" == "2" ]]; then
        prereleaseStatus=true
        updateXray
        read -r -p "按回车键返回 Xray-core 管理..." _
        xrayVersionManageMenu 1
    elif [[ "${selectXrayType}" == "3" ]]; then
        echoContent yellow "\n1.只可以回退最近的五个版本"
        echoContent yellow "2.不保证回退后一定可以正常使用"
        echoContent yellow "3.如果回退的版本不支持当前的config，则会无法连接，谨慎操作"
        echoContent skyBlue "------------------------Version-------------------------------"
        curl -s "https://api.github.com/repos/XTLS/Xray-core/releases?per_page=50" | jq -r '.[] | select(.prerelease == false and .draft == false) | .tag_name' | head -5 | awk '{print ""NR""":"$0}'
        echoContent skyBlue "--------------------------------------------------------------"
        read -r -p "请输入要回退的版本:" selectXrayVersionType
        version=$(curl -s "https://api.github.com/repos/XTLS/Xray-core/releases?per_page=50" | jq -r '.[] | select(.prerelease == false and .draft == false) | .tag_name' | head -5 | awk '{print ""NR""":"$0}' | grep "${selectXrayVersionType}:" | awk -F "[:]" '{print $2}')
        if [[ -n "${version}" ]]; then
            updateXray "${version}"
            read -r -p "按回车键返回 Xray-core 管理..." _
            xrayVersionManageMenu 1
        else
            echoContent red "\n ---> 输入有误，请重新输入"
            xrayVersionManageMenu 1
        fi
    elif [[ "${selectXrayType}" == "4" ]]; then
        handleXray stop
        read -r -p "按回车键返回 Xray-core 管理..." _
        xrayVersionManageMenu 1
    elif [[ "${selectXrayType}" == "5" ]]; then
        handleXray start
        read -r -p "按回车键返回 Xray-core 管理..." _
        xrayVersionManageMenu 1
    elif [[ "${selectXrayType}" == "6" ]]; then
        reloadCore
        read -r -p "按回车键返回 Xray-core 管理..." _
        xrayVersionManageMenu 1
    elif [[ "${selectXrayType}" == "7" ]]; then
        updateGeoSite
        read -r -p "按回车键返回 Xray-core 管理..." _
        xrayVersionManageMenu 1
    elif [[ "${selectXrayType}" == "8" ]]; then
        installCronUpdateGeo
        read -r -p "按回车键返回 Xray-core 管理..." _
        xrayVersionManageMenu 1
    elif [[ "${selectXrayType}" == "9" ]]; then
        checkLog 1
    else
        echoContent red "\n ---> 输入编号无效，请重新输入 [0-9]"
        xrayVersionManageMenu 1
    fi
}

# 更新 geosite
updateGeoSite() {
    echoContent yellow "\n来源 https://github.com/Loyalsoldier/v2ray-rules-dat"

    local version
    version=$(curl -s https://api.github.com/repos/Loyalsoldier/v2ray-rules-dat/releases?per_page=1 | jq -r '.[]|.tag_name')
    echoContent skyBlue "------------------------Version-------------------------------"
    echo "version:${version}"
    local geoDir="${2:-${configPath}../}"
    local downloadStatus=0
    local -a wgetArgs=(-c -q)
    if [[ "${release}" != "alpine" && -n "${wgetShowProgressStatus}" ]]; then
        wgetArgs+=("${wgetShowProgressStatus}")
    fi
    local geoTempDir
    mkdir -p "${geoDir}" || return 1
    geoTempDir=$(mktemp -d "${geoDir}.geo.XXXXXX") || return 1
    wget "${wgetArgs[@]}" -P "${geoTempDir}" "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/download/${version}/geosite.dat" &&
        wget "${wgetArgs[@]}" -P "${geoTempDir}" "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/download/${version}/geoip.dat" || downloadStatus=1
    if [[ "${downloadStatus}" != 0 || ! -s "${geoTempDir}/geosite.dat" || ! -s "${geoTempDir}/geoip.dat" ]]; then
        rm -rf "${geoTempDir}"
        echoContent red " ---> GeoSite/GeoIP下载失败，保留当前文件"
        return 1
    fi
    if ! mv -f "${geoTempDir}/geosite.dat" "${geoDir}geosite.dat" ||
        ! mv -f "${geoTempDir}/geoip.dat" "${geoDir}geoip.dat"; then
        rm -rf "${geoTempDir}"
        return 1
    fi
    rm -rf "${geoTempDir}"
    if [[ "${1:-}" != false ]]; then
        reloadCore || return 1
    fi
    echoContent green " ---> 更新完毕"

}

# 更新Xray
updateXray() {
    readInstallType

    if [[ -z "${coreInstallType}" || "${coreInstallType}" != "1" ]]; then

        if [[ "${prereleaseStatus}" == "true" ]]; then
            version=$(curl -s "https://api.github.com/repos/XTLS/Xray-core/releases?per_page=5" | jq -r ".[]|select (.prerelease==${prereleaseStatus})|.tag_name" | head -1)
        else
            version=$(curl -s https://api.github.com/repos/XTLS/Xray-core/releases/latest | jq -r .tag_name)
        fi

        if [[ -n "$1" ]]; then
            version=$1
        fi

        echoContent green " ---> Xray-core版本:${version}"

        installCoreRelease xray "${version}" || return 1
        handleXray stop transaction || return 1
        handleXray start transaction || return 1
    else
        echoContent green " ---> 当前版本:v$(/etc/v2ray-agent/xray/xray --version | awk '{print $2}' | head -1)"

        if [[ "${prereleaseStatus}" == "true" ]]; then
            remoteVersion=$(curl -s "https://api.github.com/repos/XTLS/Xray-core/releases?per_page=5" | jq -r ".[]|select (.prerelease==${prereleaseStatus})|.tag_name" | head -1)
        else
            remoteVersion=$(curl -s https://api.github.com/repos/XTLS/Xray-core/releases/latest | jq -r .tag_name)
        fi

        if [[ "${prereleaseStatus}" == "true" ]]; then
            echoContent green " ---> 最新Pre版本:${remoteVersion}"
        else
            echoContent green " ---> 最新版本:${remoteVersion}"
        fi

        if [[ -n "$1" ]]; then
            version=$1
        else
            version=${remoteVersion}
        fi

        if [[ -n "$1" ]]; then
            read -r -p "回退版本为${version}，是否继续？[y/n]:" rollbackXrayStatus
            if [[ "${rollbackXrayStatus}" == "y" ]]; then
                echoContent green " ---> 当前Xray-core版本:$(/etc/v2ray-agent/xray/xray --version | awk '{print $2}' | head -1)"

                installCoreRelease xray "${version}" || return 1
                handleXray stop transaction || return 1
                handleXray start transaction || return 1
            else
                echoContent green " ---> 放弃回退版本"
            fi
        elif [[ "${version}" == "v$(/etc/v2ray-agent/xray/xray --version | awk '{print $2}' | head -1)" ]]; then
            if [[ "${prereleaseStatus}" == "true" ]]; then
                read -r -p "当前版本与最新Pre版本相同，是否重新安装？[y/n]:" reInstallXrayStatus
            else
                read -r -p "当前版本与最新版相同，是否重新安装？[y/n]:" reInstallXrayStatus
            fi
            if [[ "${reInstallXrayStatus}" == "y" ]]; then
                installCoreRelease xray "${version}" || return 1
                handleXray stop transaction || return 1
                handleXray start transaction || return 1
            else
                echoContent green " ---> 放弃重新安装"
            fi
        else
            if [[ "${prereleaseStatus}" == "true" ]]; then
                read -r -p "最新Pre版本为:${version}，是否更新？[y/n]:" installXrayStatus
            else
                read -r -p "最新版本为:${version}，是否更新？[y/n]:" installXrayStatus
            fi
            if [[ "${installXrayStatus}" == "y" ]]; then
                installCoreRelease xray "${version}" || return 1
                handleXray stop transaction || return 1
                handleXray start transaction || return 1
            else
                echoContent green " ---> 放弃更新"
            fi

        fi
    fi
}

# 验证整个服务是否可用
checkGFWStatue() {
    readInstallType
    echoContent skyBlue "\n进度 $1/${totalProgress} : 验证服务启动状态"
    if [[ "${coreInstallType}" == "1" ]] && [[ -n $(pgrep -f "xray/xray") ]]; then
        echoContent green " ---> 服务启动成功"
    elif [[ "${coreInstallType}" == "2" ]] && [[ -n $(pgrep -f "sing-box/sing-box") ]]; then
        echoContent green " ---> 服务启动成功"
    else
        echoContent red " ---> 服务启动失败，请检查终端是否有日志打印"
        exit 0
    fi
}

# 安装alpine开机启动
installAlpineStartup() {
    local serviceName=$1
    if [[ "${serviceName}" == "sing-box" ]]; then
        cat <<EOF >"/etc/init.d/${serviceName}"
#!/sbin/openrc-run

description="sing-box service"
command="/etc/v2ray-agent/sing-box/sing-box"
command_args="run -c /etc/v2ray-agent/sing-box/conf/config.json"
command_background=true
pidfile="/var/run/sing-box.pid"
EOF
    elif [[ "${serviceName}" == "xray" ]]; then
        cat <<EOF >"/etc/init.d/${serviceName}"
#!/sbin/openrc-run

description="xray service"
command="/etc/v2ray-agent/xray/xray"
command_args="run -confdir /etc/v2ray-agent/xray/conf"
command_background=true
pidfile="/var/run/xray.pid"
start_pre() {
    test ! -f /etc/v2ray-agent/xray/.routing-pending/publishing
}
EOF
    fi

    chmod +x "/etc/init.d/${serviceName}"
}

# sing-box开机自启
installSingBoxService() {
    echoContent skyBlue "\n进度  $1/${totalProgress} : 配置sing-box开机自启"
    local execStart='/etc/v2ray-agent/sing-box/sing-box run -c /etc/v2ray-agent/sing-box/conf/config.json'

    if [[ -n $(find /bin /usr/bin -name "systemctl") && "${release}" != "alpine" ]]; then
        rm -rf /etc/systemd/system/sing-box.service
        touch /etc/systemd/system/sing-box.service
        cat <<EOF >/etc/systemd/system/sing-box.service
[Unit]
Description=Sing-Box Service
Documentation=https://sing-box.sagernet.org
After=network.target nss-lookup.target

[Service]
User=root
WorkingDirectory=/root
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW CAP_SYS_PTRACE CAP_DAC_READ_SEARCH
AmbientCapabilities=CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW CAP_SYS_PTRACE CAP_DAC_READ_SEARCH
ExecStart=${execStart}
ExecReload=/bin/kill -HUP \$MAINPID
Restart=on-failure
RestartSec=10
LimitNPROC=infinity
LimitNOFILE=infinity

[Install]
WantedBy=multi-user.target
EOF
        [[ $? == 0 ]] || return 1
        if [[ "$2" == defer ]]; then
            systemctl daemon-reload || return 1
        else bootStartup "sing-box.service"; fi
    elif [[ "${release}" == "alpine" ]]; then
        installAlpineStartup "sing-box" || return 1
        if [[ "$2" != defer ]]; then bootStartup "sing-box"; fi
    else
        return 1
    fi

    if [[ "$2" == defer ]]; then
        echoContent skyBlue ' ---> sing-box 服务已注册，等待启动验证'
    else
        echoContent green " ---> 配置sing-box开机启动完毕"
    fi
}

# Xray开机自启
installXrayService() {
    echoContent skyBlue "\n进度  $1/${totalProgress} : 配置Xray开机自启"
    execStart='/etc/v2ray-agent/xray/xray run -confdir /etc/v2ray-agent/xray/conf'
    if [[ -n $(find /bin /usr/bin -name "systemctl") ]]; then
        rm -rf /etc/systemd/system/xray.service
        touch /etc/systemd/system/xray.service
        cat <<EOF >/etc/systemd/system/xray.service
[Unit]
Description=Xray Service
Documentation=https://github.com/xtls
After=network.target nss-lookup.target
[Service]
User=root
ExecStartPre=/bin/sh -c 'test ! -f /etc/v2ray-agent/xray/.routing-pending/publishing'
ExecStart=${execStart}
Restart=on-failure
RestartPreventExitStatus=23
LimitNPROC=infinity
LimitNOFILE=infinity
[Install]
WantedBy=multi-user.target
EOF
        bootStartup "xray.service"
        echoContent green " ---> 配置Xray开机自启成功"
    elif [[ "${release}" == "alpine" ]]; then
        installAlpineStartup "xray"
        bootStartup "xray"
    fi
}

# 操作Hysteria
handleHysteria() {
    # shellcheck disable=SC2010
    if find /bin /usr/bin | grep -q systemctl && ls /etc/systemd/system/ | grep -q hysteria.service; then
        if [[ -z $(pgrep -f "hysteria/hysteria") ]] && [[ "$1" == "start" ]]; then
            systemctl start hysteria.service
        elif [[ -n $(pgrep -f "hysteria/hysteria") ]] && [[ "$1" == "stop" ]]; then
            systemctl stop hysteria.service
        fi
    fi
    sleep 0.8

    if [[ "$1" == "start" ]]; then
        if [[ -n $(pgrep -f "hysteria/hysteria") ]]; then
            echoContent green " ---> Hysteria启动成功"
        else
            echoContent red "Hysteria启动失败"
            echoContent red "请手动执行【/etc/v2ray-agent/hysteria/hysteria --log-level debug -c /etc/v2ray-agent/hysteria/conf/config.json server】，查看错误日志"
            exit 0
        fi
    elif [[ "$1" == "stop" ]]; then
        if [[ -z $(pgrep -f "hysteria/hysteria") ]]; then
            echoContent green " ---> Hysteria关闭成功"
        else
            echoContent red "Hysteria关闭失败"
            echoContent red "请手动执行【ps -ef|grep -v grep|grep hysteria|awk '{print \$2}'|xargs kill -9】"
            exit 0
        fi
    fi
}

# 操作sing-box
handleSingBox() {
    if [[ -f "/etc/systemd/system/sing-box.service" ]]; then
        if [[ -z $(pgrep -f "sing-box") ]] && [[ "$1" == "start" ]]; then
            if [[ "${3:-}" == staged ]]; then
                singBoxMergeConfig preserve || return 1
            else
                singBoxMergeConfig || return 1
            fi
            systemctl start sing-box.service
        elif [[ -n $(pgrep -f "sing-box") ]] && [[ "$1" == "stop" ]]; then
            systemctl stop sing-box.service
        fi
    elif [[ -f "/etc/init.d/sing-box" ]]; then
        if [[ -z $(pgrep -f "sing-box") ]] && [[ "$1" == "start" ]]; then
            if [[ "${3:-}" == staged ]]; then
                singBoxMergeConfig preserve || return 1
            else
                singBoxMergeConfig || return 1
            fi
            rc-service sing-box start
        elif [[ -n $(pgrep -f "sing-box") ]] && [[ "$1" == "stop" ]]; then
            rc-service sing-box stop
        fi
    fi
    sleep 1

    if [[ "$1" == "start" ]]; then
        if [[ -n $(pgrep -f "sing-box") ]]; then
            echoContent green " ---> sing-box启动成功"
        else
            echoContent red "sing-box启动失败"
            echoContent yellow "请手动执行【 /etc/v2ray-agent/sing-box/sing-box merge config.json -C /etc/v2ray-agent/sing-box/conf/config/ -D /etc/v2ray-agent/sing-box/conf/ 】，查看错误日志"
            echo
            echoContent yellow "如上面命令没有错误，请手动执行【 /etc/v2ray-agent/sing-box/sing-box run -c /etc/v2ray-agent/sing-box/conf/config.json 】，查看错误日志"
            return 1
        fi
    elif [[ "$1" == "stop" ]]; then
        if [[ -z $(pgrep -f "sing-box") ]]; then
            echoContent green " ---> sing-box关闭成功"
        else
            echoContent red " ---> sing-box关闭失败"
            echoContent red "请手动执行【ps -ef|grep -v grep|grep sing-box|awk '{print \$2}'|xargs kill -9】"
            return 1
        fi
    fi
}

# 操作xray
handleXray() {
    # SOCKS5 transactions already validated and published Xray fragments.
    if [[ "$1" == start && "${3:-}" != staged ]]; then
        socks5OutboundRefreshXray || return 1
    fi
    if [[ -n $(find /bin /usr/bin -name "systemctl") ]] && [[ -n $(find /etc/systemd/system/ -name "xray.service") ]]; then
        if [[ -z $(pgrep -f "xray/xray") ]] && [[ "$1" == "start" ]]; then
            systemctl start xray.service
        elif [[ -n $(pgrep -f "xray/xray") ]] && [[ "$1" == "stop" ]]; then
            systemctl stop xray.service
        fi
    elif [[ -f "/etc/init.d/xray" ]]; then
        if [[ -z $(pgrep -f "xray/xray") ]] && [[ "$1" == "start" ]]; then
            rc-service xray start
        elif [[ -n $(pgrep -f "xray/xray") ]] && [[ "$1" == "stop" ]]; then
            rc-service xray stop
        fi
    fi

    sleep 0.8

    if [[ "$1" == "start" ]]; then
        if [[ -n $(pgrep -f "xray/xray") ]]; then
            echoContent green " ---> Xray启动成功"
        else
            echoContent red "Xray启动失败"
            echoContent red "请手动执行以下的命令后【/etc/v2ray-agent/xray/xray -confdir /etc/v2ray-agent/xray/conf】将错误日志进行反馈"
            return 1
        fi
    elif [[ "$1" == "stop" ]]; then
        if [[ -z $(pgrep -f "xray/xray") ]]; then
            echoContent green " ---> Xray关闭成功"
        else
            echoContent red "xray关闭失败"
            echoContent red "请手动执行【ps -ef|grep -v grep|grep xray|awk '{print \$2}'|xargs kill -9】"
            return 1
        fi
    fi
}

# 读取Xray用户数据并初始化
initXrayClients() {
    local type=",${1:-},"
    local newUUID=${2:-}
    local newEmail=${3:-}
    if [[ -n "${newUUID}" ]]; then
        local newUser=
        newUser="{\"id\":\"${newUUID}\",\"flow\":\"xtls-rprx-vision\",\"email\":\"${newEmail}-VLESS_TCP/TLS_Vision\"}"
        currentClients=$(echo "${currentClients}" | jq -r ". +=[${newUser}]")
    fi
    local users=
    users=[]
    while read -r user; do
        uuid=$(echo "${user}" | jq -r .id//.uuid//.auth)
        email=$(echo "${user}" | jq -r .email//.name | awk -F "[-]" '{print $1}')
        currentUser=
        if echo "${type}" | grep -q "0"; then
            currentUser="{\"id\":\"${uuid}\",\"flow\":\"xtls-rprx-vision\",\"email\":\"${email}-VLESS_TCP/TLS_Vision\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # VLESS WS
        if echo "${type}" | grep -q ",1,"; then
            currentUser="{\"id\":\"${uuid}\",\"email\":\"${email}-VLESS_WS\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi
        # VLESS XHTTP
        if echo "${type}" | grep -q ",12,"; then
            currentUser="{\"id\":\"${uuid}\",\"email\":\"${email}-VLESS_Reality_XHTTP\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi
        # VLESS XHTTP TLS tunnel
        if echo "${type}" | grep -q ",14,"; then
            currentUser="{\"id\":\"${uuid}\",\"email\":\"${email}-VLESS_XHTTP_TLS\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi
        # trojan grpc
        if echo "${type}" | grep -q ",2,"; then
            currentUser="{\"password\":\"${uuid}\",\"email\":\"${email}-Trojan_gRPC\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi
        # VMess WS
        if echo "${type}" | grep -q ",3,"; then
            currentUser="{\"id\":\"${uuid}\",\"email\":\"${email}-VMess_WS\",\"alterId\": 0}"

            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # trojan tcp
        if echo "${type}" | grep -q ",4,"; then
            currentUser="{\"password\":\"${uuid}\",\"email\":\"${email}-trojan_tcp\"}"

            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # vless grpc
        if echo "${type}" | grep -q ",5,"; then
            currentUser="{\"id\":\"${uuid}\",\"email\":\"${email}-vless_grpc\"}"

            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # hysteria
        if echo "${type}" | grep -q ",6,"; then
            if [[ "${coreInstallType}" == "1" ]]; then
                currentUser="{\"auth\":\"${uuid}\",\"email\":\"${email}-xray_hysteria2\"}"
            else
                currentUser="{\"password\":\"${uuid}\",\"name\":\"${email}-singbox_hysteria2\"}"
            fi

            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # vless reality vision
        if echo "${type}" | grep -q ",7,"; then
            currentUser="{\"id\":\"${uuid}\",\"email\":\"${email}-vless_reality_vision\",\"flow\":\"xtls-rprx-vision\"}"

            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # vless reality grpc
        if echo "${type}" | grep -q ",8,"; then
            currentUser="{\"id\":\"${uuid}\",\"email\":\"${email}-vless_reality_grpc\",\"flow\":\"\"}"

            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi
        # tuic
        if echo "${type}" | grep -q ",9,"; then
            currentUser="{\"uuid\":\"${uuid}\",\"password\":\"${uuid}\",\"name\":\"${email}-singbox_tuic\"}"

            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

    done < <(echo "${currentClients}" | jq -c '.[]')
    echo "${users}"
}
# 读取singbox用户数据并初始化
initSingBoxClients() {
    local type=",${1:-},"
    local newUUID=${2:-}
    local newName=${3:-}

    if [[ -n "${newUUID}" ]]; then
        local newUser=
        newUser="{\"uuid\":\"${newUUID}\",\"flow\":\"xtls-rprx-vision\",\"name\":\"${newName}-VLESS_TCP/TLS_Vision\"}"
        currentClients=$(echo "${currentClients}" | jq -r ". +=[${newUser}]")
    fi
    local users=
    users=[]
    while read -r user; do
        uuid=$(echo "${user}" | jq -r .uuid//.id//.password)
        name=$(echo "${user}" | jq -r .name//.email//.username | awk -F "[-]" '{print $1}')
        currentUser=
        # VLESS Vision
        if echo "${type}" | grep -q ",0,"; then
            currentUser="{\"uuid\":\"${uuid}\",\"flow\":\"xtls-rprx-vision\",\"name\":\"${name}-VLESS_TCP/TLS_Vision\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi
        # VLESS WS
        if echo "${type}" | grep -q ",1,"; then
            currentUser="{\"uuid\":\"${uuid}\",\"name\":\"${name}-VLESS_WS\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi
        # VMess ws
        if echo "${type}" | grep -q ",3,"; then
            currentUser="{\"uuid\":\"${uuid}\",\"name\":\"${name}-VMess_WS\",\"alterId\": 0}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # trojan
        if echo "${type}" | grep -q ",4,"; then
            currentUser="{\"password\":\"${uuid}\",\"name\":\"${name}-Trojan_TCP\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # VLESS Reality Vision
        if echo "${type}" | grep -q ",7,"; then
            currentUser="{\"uuid\":\"${uuid}\",\"flow\":\"xtls-rprx-vision\",\"name\":\"${name}-VLESS_Reality_Vision\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi
        # VLESS Reality gRPC
        if echo "${type}" | grep -q ",8,"; then
            currentUser="{\"uuid\":\"${uuid}\",\"name\":\"${name}-VLESS_Reality_gPRC\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # hysteria2
        if echo "${type}" | grep -q ",6,"; then
            currentUser="{\"password\":\"${uuid}\",\"name\":\"${name}-singbox_hysteria2\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # tuic
        if echo "${type}" | grep -q ",9,"; then
            currentUser="{\"uuid\":\"${uuid}\",\"password\":\"${uuid}\",\"name\":\"${name}-singbox_tuic\"}"

            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        # naive
        if echo "${type}" | grep -q ",10,"; then
            currentUser="{\"password\":\"${uuid}\",\"username\":\"${name}-singbox_naive\"}"

            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi
        # VMess HTTPUpgrade
        if echo "${type}" | grep -q ",11,"; then
            currentUser="{\"uuid\":\"${uuid}\",\"name\":\"${name}-VMess_HTTPUpgrade\",\"alterId\": 0}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi
        # anytls
        if echo "${type}" | grep -q ",13,"; then
            currentUser="{\"password\":\"${uuid}\",\"name\":\"${name}-anytls\"}"
            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

        if echo "${type}" | grep -q ",20,"; then
            currentUser="{\"username\":\"${uuid}\",\"password\":\"${uuid}\"}"

            users=$(echo "${users}" | jq -r ". +=[${currentUser}]")
        fi

    done < <(echo "${currentClients}" | jq -c '.[]')
    echo "${users}"
}

# 初始化hysteria端口
initHysteriaPort() {
    readSingBoxConfig
    if [[ "${goldenTrioPreset}" == "true" ]]; then
        hysteriaPort=443
        allowPort "${hysteriaPort}"
        allowPort "${hysteriaPort}" "udp"
        echoContent yellow "\n ---> [黄金3件套] Hysteria2 自动分配端口: UDP ${hysteriaPort}"
        return 0
    fi
    if [[ -n "${hysteriaPort}" ]]; then
        read -r -p "读取到上次安装时的端口，是否使用上次安装时的端口？[y/n]:" historyHysteriaPortStatus
        if [[ "${historyHysteriaPortStatus}" == "y" ]]; then
            echoContent yellow "\n ---> 端口: ${hysteriaPort}"
        else
            hysteriaPort=
        fi
    fi

    if [[ -z "${hysteriaPort}" ]]; then
        echo
        echoContent yellow "请输入Hysteria端口[回车随机10000-30000]，不可与其他服务重复"
        read -r -p "端口:" hysteriaPort
        if [[ -z "${hysteriaPort}" ]]; then
            hysteriaPort=$((RANDOM % 20001 + 10000))
        fi
    fi
    if [[ -z ${hysteriaPort} ]]; then
        echoContent red " ---> 端口不可为空"
        initHysteriaPort "$2"
    elif ((hysteriaPort < 1 || hysteriaPort > 65535)); then
        echoContent red " ---> 端口不合法"
        initHysteriaPort "$2"
    fi
    allowPort "${hysteriaPort}"
    allowPort "${hysteriaPort}" "udp"
}

# 初始化hysteria网络信息
initHysteria2Network() {
    local defaultDown="${1:-100}" defaultUp="${2:-50}" input

    echoContent yellow "请输入本地带宽峰值的下行速度（默认：${defaultDown}，填 0 不设置/走 BBR，单位：Mbps）"
    while true; do
        read -r -p "下行速度:" input
        if [[ -z "${input}" ]]; then
            hysteria2ClientDownloadSpeed="${defaultDown}"
            break
        elif [[ "${input}" =~ ^[0-9]+$ ]]; then
            hysteria2ClientDownloadSpeed="$((10#${input}))"
            break
        else
            echoContent red " ---> 输入不合法，请输入非负整数（填 0 表示不设置/走 BBR）"
        fi
    done
    echoContent green "\n ---> 下行速度: $([[ "${hysteria2ClientDownloadSpeed}" == "0" ]] && echo "不设置 (BBR 自适应)" || echo "${hysteria2ClientDownloadSpeed} Mbps")\n"

    echoContent yellow "请输入本地带宽峰值的上行速度（默认：${defaultUp}，填 0 不设置/走 BBR，单位：Mbps）"
    while true; do
        read -r -p "上行速度:" input
        if [[ -z "${input}" ]]; then
            hysteria2ClientUploadSpeed="${defaultUp}"
            break
        elif [[ "${input}" =~ ^[0-9]+$ ]]; then
            hysteria2ClientUploadSpeed="$((10#${input}))"
            break
        else
            echoContent red " ---> 输入不合法，请输入非负整数（填 0 表示不设置/走 BBR）"
        fi
    done
    echoContent green "\n ---> 上行速度: $([[ "${hysteria2ClientUploadSpeed}" == "0" ]] && echo "不设置 (BBR 自适应)" || echo "${hysteria2ClientUploadSpeed} Mbps")\n"
}

# Port hopping rules are owned per protocol; never flush another firewall's rules.
validPortHoppingConfig() {
    [[ "$1" == hysteria2 || "$1" == tuic ]] || return 1
    local number
    for number in "$2" "$3" "$4" "${5:-60}"; do
        [[ "${number}" =~ ^[0-9]{1,5}$ ]] || return 1
    done
    ((10#$2 >= 1 && 10#$2 <= 10#$3 && 10#$3 <= 65535 && 10#$4 >= 1 && 10#$4 <= 65535 && 10#${5:-60} >= 5 && 10#${5:-60} <= 86400))
}

portHoppingBackend() {
    if command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
        echo firewalld
    elif command -v nft >/dev/null 2>&1 && nft list tables >/dev/null 2>&1; then
        echo nftables
    elif command -v iptables >/dev/null 2>&1 && iptables -w -t nat -S PREROUTING >/dev/null 2>&1; then
        echo iptables
    else
        return 1
    fi
}

# Also read rules created by older installers, whose metadata was not saved.
loadPortHoppingConfig() {
    local type=$1 targetPort=$2 tool saved ports
    hoppingBackend='' hoppingStart='' hoppingEnd='' hoppingTarget='' hoppingZone='' hoppingFamilies=''
    hoppingInterval=60
    [[ "${type}" == hysteria2 || "${type}" == tuic ]] || return 1
    local state="/etc/v2ray-agent/port-hopping/${type}.json"
    if [[ -f "${state}" ]]; then
        saved=$(jq -er '[.backend, .start, .end, .target, .interval, .families, .zone] | map(tostring) | join("|")' "${state}") || return 1
        IFS='|' read -r hoppingBackend hoppingStart hoppingEnd hoppingTarget hoppingInterval hoppingFamilies hoppingZone <<<"${saved}"
        [[ "${hoppingBackend}" == nftables || "${hoppingBackend}" == iptables || "${hoppingBackend}" == firewalld || "${hoppingBackend}" == legacy-iptables || "${hoppingBackend}" == legacy-firewalld ]] || return 1
        [[ "${hoppingFamilies}" == 4 || "${hoppingFamilies}" == 4,6 ]] || return 1
        [[ "${hoppingZone}" =~ ^[a-zA-Z0-9_-]*$ ]] || return 1
        validPortHoppingConfig "${type}" "${hoppingStart}" "${hoppingEnd}" "${hoppingTarget}" "${hoppingInterval}"
        return $?
    fi
    for tool in iptables-save ip6tables-save; do
        command -v "${tool}" >/dev/null 2>&1 || continue
        saved=$("${tool}" -t nat 2>/dev/null) || continue
        ports=$(echo "${saved}" | awk -v tag="mack-a_${type}_portHopping" '
            $1 == "-A" && $2 == "PREROUTING" {
                matchTag=0; range=""; target=""
                for (i=3; i<=NF; i++) {
                    if ($i == "--comment" && $(i+1) == tag) matchTag=1
                    if ($i == "--comment" && $(i+1) == "\"" tag "\"") matchTag=1
                    if ($i == "--dport") range=$(i+1)
                    if ($i == "--to-destination" || $i == "--to-ports") target=$(i+1)
                }
                if (matchTag) {gsub(/:/, " ", range); sub(/^:/, "", target); print range, target; exit}
            }')
        if [[ -n "${ports}" ]]; then
            read -r hoppingStart hoppingEnd hoppingTarget <<<"${ports}"
            hoppingBackend=legacy-iptables
            validPortHoppingConfig "${type}" "${hoppingStart}" "${hoppingEnd}" "${hoppingTarget}" && return 0
        fi
    done
    if [[ -n "${targetPort}" ]] && command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
        hoppingZone=$(firewall-cmd --get-default-zone) || return 1
        saved=$(firewall-cmd --zone="${hoppingZone}" --list-forward-ports) || return 1
        ports=$(echo "${saved}" | tr ' ' '\n' | awk -F '[:=]' -v target="${targetPort}" '
            $1 == "port" && $3 == "proto" && $4 == "udp" && $5 == "toport" && $6 == target && $7 == "toaddr" && $8 == "" && $2 ~ /^[0-9]+$/ && $2 >= 30000 && $2 <= 40000 {print $2}' | sort -n)
        if [[ -n "${ports}" ]]; then
            hoppingStart=$(echo "${ports}" | head -1)
            hoppingEnd=$(echo "${ports}" | tail -1)
            hoppingTarget=${targetPort}
            hoppingBackend=legacy-firewalld
            validPortHoppingConfig "${type}" "${hoppingStart}" "${hoppingEnd}" "${hoppingTarget}" && return 0
        fi
    fi
    hoppingStart='' hoppingEnd=''
    return 1
}

readPortHopping() {
    local type=$1 targetPort=$2
    local hoppingBackend hoppingStart hoppingEnd hoppingTarget hoppingInterval hoppingFamilies hoppingZone
    if ! loadPortHoppingConfig "${type}" "${targetPort}"; then
        hoppingStart='' hoppingEnd=''
    fi
    # A reinstalled inbound may use a different port. Do not export a stale range.
    if [[ "${hoppingTarget}" != "${targetPort}" ]]; then
        hoppingStart='' hoppingEnd=''
    fi
    if [[ "${type}" == hysteria2 ]]; then
        hysteria2PortHoppingStart=${hoppingStart}
        hysteria2PortHoppingEnd=${hoppingEnd}
        hysteria2PortHopping=
        hysteria2HopInterval=${hoppingInterval:-60}
        [[ -z "${hoppingStart}" ]] || hysteria2PortHopping="${hoppingStart}-${hoppingEnd}"
    elif [[ "${type}" == tuic ]]; then
        tuicPortHoppingStart=${hoppingStart}
        tuicPortHoppingEnd=${hoppingEnd}
        tuicPortHopping=
        [[ -z "${hoppingStart}" ]] || tuicPortHopping="${hoppingStart}-${hoppingEnd}"
    fi
}

installPortHoppingService() {
    cat >/etc/v2ray-agent/port-hopping/restore.sh <<'RESTORE' || return 1
#!/bin/sh
set -e
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
for file in /etc/v2ray-agent/port-hopping/*.nft; do
    [ -f "$file" ] || continue
    table=$(sed -n 's/^table inet \([a-zA-Z0-9_]*\) {$/\1/p' "$file")
    [ -n "$table" ] || exit 1
    nft list table inet "$table" >/dev/null 2>&1 || nft -f "$file"
done
for file in /etc/v2ray-agent/port-hopping/*.iptables; do
    [ ! -f "$file" ] || /bin/sh "$file" add
done
RESTORE
    chmod 700 /etc/v2ray-agent/port-hopping/restore.sh || return 1
    if [[ "${release}" == alpine ]]; then
        cat >/etc/init.d/v2ray-agent-port-hopping <<'OPENRC' || return 1
#!/sbin/openrc-run
description="Restore v2ray-agent port hopping"
depend() {
    need net
    after nftables iptables
    before sing-box
}
start() {
    /bin/sh /etc/v2ray-agent/port-hopping/restore.sh
}
OPENRC
        chmod 700 /etc/init.d/v2ray-agent-port-hopping && rc-update add v2ray-agent-port-hopping default
    else
        cat >/etc/systemd/system/v2ray-agent-port-hopping.service <<'SYSTEMD' || return 1
[Unit]
Description=Restore v2ray-agent port hopping
After=network-pre.target nftables.service netfilter-persistent.service ufw.service
Before=sing-box.service
[Service]
Type=oneshot
ExecStart=/bin/sh /etc/v2ray-agent/port-hopping/restore.sh
RemainAfterExit=yes
[Install]
WantedBy=multi-user.target
SYSTEMD
        systemctl daemon-reload && systemctl enable v2ray-agent-port-hopping.service
    fi
}

cleanupPortHoppingService() {
    if compgen -G '/etc/v2ray-agent/port-hopping/*.nft' >/dev/null || compgen -G '/etc/v2ray-agent/port-hopping/*.iptables' >/dev/null; then
        return 0
    fi
    if [[ -f /etc/init.d/v2ray-agent-port-hopping ]]; then
        rc-update del v2ray-agent-port-hopping default || return 1
        rm -f /etc/init.d/v2ray-agent-port-hopping
    fi
    if [[ -f /etc/systemd/system/v2ray-agent-port-hopping.service ]]; then
        systemctl disable --now v2ray-agent-port-hopping.service || return 1
        rm -f /etc/systemd/system/v2ray-agent-port-hopping.service
        systemctl daemon-reload || return 1
    fi
    rm -f /etc/v2ray-agent/port-hopping/restore.sh
}

firewalldPortHoppingRule() {
    printf 'rule family="ipv%s" forward-port port="%s-%s" protocol="udp" to-port="%s"' "$1" "$2" "$3" "$4"
}

# Query before changing a rule: an absent rule is OK, a query error is not.
changeFirewalldPortHopping() {
    local action=$1 zone=$2 start=$3 end=$4 targetPort=$5 family mode rule status
    for family in 4 6; do
        rule=$(firewalldPortHoppingRule "${family}" "${start}" "${end}" "${targetPort}")
        for mode in runtime permanent; do
            local options=(--zone="${zone}")
            [[ "${mode}" != permanent ]] || options+=(--permanent)
            firewall-cmd "${options[@]}" --query-rich-rule="${rule}" >/dev/null 2>&1
            status=$?
            ((status == 0 || status == 1)) || return 1
            if [[ "${action}" == check ]]; then
                ((status == 1)) || return 1
            elif [[ "${action}" == add && "${status}" == 1 ]]; then
                firewall-cmd "${options[@]}" --add-rich-rule="${rule}" >/dev/null || return 1
            elif [[ "${action}" == delete && "${status}" == 0 ]]; then
                firewall-cmd "${options[@]}" --remove-rich-rule="${rule}" >/dev/null || return 1
            fi
        done
    done
}

createPortHoppingRules() {
    local type=$1 start=$2 end=$3 targetPort=$4 interval=${5:-60}
    validPortHoppingConfig "${type}" "${start}" "${end}" "${targetPort}" "${interval}" || return 1
    start=$((10#${start}))
    end=$((10#${end}))
    targetPort=$((10#${targetPort}))
    interval=$((10#${interval}))
    local hoppingBackend hoppingStart hoppingEnd hoppingTarget hoppingInterval hoppingFamilies hoppingZone
    [[ ! -e "/etc/v2ray-agent/port-hopping/${type}.json" ]] || return 1
    if loadPortHoppingConfig "${type}" "${targetPort}"; then
        return 1
    fi
    local otherType=tuic otherTarget=${singBoxTuicPort} otherRange
    if [[ "${type}" == tuic ]]; then
        otherType=hysteria2
        otherTarget=${xrayHysteria2Port:-${singBoxHysteria2Port}}
    fi
    otherRange=$(loadPortHoppingConfig "${otherType}" "${otherTarget}" && echo "${hoppingStart} ${hoppingEnd}")
    if [[ -n "${otherRange}" ]]; then
        local otherStart otherEnd
        read -r otherStart otherEnd <<<"${otherRange}"
        ((end < otherStart || start > otherEnd)) || return 1
    fi
    local backend zone='' families=4 dir=/etc/v2ray-agent/port-hopping file extension status=0
    backend=$(portHoppingBackend) || return 1
    mkdir -p "${dir}" && chmod 700 "${dir}" || return 1
    file="${dir}/${type}"
    case "${backend}" in
    nftables)
        # Refuse to overwrite an existing table without its ownership metadata.
        if nft list table inet "v2ray_agent_${type}" >/dev/null 2>&1; then
            return 1
        fi
        extension=nft
        if ! cat >"${file}.nft.tmp" <<NFT; then
table inet v2ray_agent_${type} {
    chain prerouting {
        type nat hook prerouting priority dstnat; policy accept;
        fib daddr type local udp dport ${start}-${end} counter redirect to :${targetPort} comment "mack-a_${type}_portHopping"
    }
}
NFT

            rm -f "${file}.nft.tmp"
            return 1
        fi
        if ! nft -c -f "${file}.nft.tmp"; then
            rm -f "${file}.nft.tmp"
            return 1
        fi
        ;;
    iptables)
        if [[ -n $(cat /proc/net/if_inet6 2>/dev/null) ]]; then
            command -v ip6tables >/dev/null 2>&1 && ip6tables -w -t nat -S PREROUTING >/dev/null 2>&1 || return 1
            families=4,6
        fi
        extension=iptables
        if ! cat >"${file}.iptables.tmp" <<IPTABLES; then
#!/bin/sh
set -e
HOPPING_ACTION=\${1:-add}
for tool in iptables $([[ "${families}" != 4,6 ]] || echo ip6tables); do
    if "\$tool" -w -t nat -C PREROUTING -p udp --dport ${start}:${end} -m addrtype --dst-type LOCAL -m comment --comment mack-a_${type}_portHopping -j REDIRECT --to-ports ${targetPort} 2>/dev/null; then
        [ "\$HOPPING_ACTION" != delete ] || "\$tool" -w -t nat -D PREROUTING -p udp --dport ${start}:${end} -m addrtype --dst-type LOCAL -m comment --comment mack-a_${type}_portHopping -j REDIRECT --to-ports ${targetPort}
    else
        status=\$?
        [ "\$status" -eq 1 ] || exit "\$status"
        [ "\$HOPPING_ACTION" = delete ] || "\$tool" -w -t nat -A PREROUTING -p udp --dport ${start}:${end} -m addrtype --dst-type LOCAL -m comment --comment mack-a_${type}_portHopping -j REDIRECT --to-ports ${targetPort}
    fi
done
IPTABLES

            rm -f "${file}.iptables.tmp"
            return 1
        fi
        ;;
    firewalld)
        zone=$(firewall-cmd --get-default-zone) || return 1
        [[ "${zone}" =~ ^[a-zA-Z0-9_-]+$ ]] || return 1
        changeFirewalldPortHopping check "${zone}" "${start}" "${end}" "${targetPort}" || return 1
        ;;
    esac
    # Publish ownership before changing the firewall, so failed rollback is retryable.
    if ! jq -n --arg backend "${backend}" --arg zone "${zone}" --arg families "${families}" \
        --argjson start "${start}" --argjson endPort "${end}" --argjson target "${targetPort}" --argjson interval "${interval}" \
        '{backend:$backend,start:$start,end:$endPort,target:$target,interval:$interval,zone:$zone,families:$families}' >"${file}.json.tmp" ||
        ! mv "${file}.json.tmp" "${file}.json"; then
        rm -f "${file}.json.tmp" "${file}.nft.tmp" "${file}.iptables.tmp"
        return 1
    fi
    if [[ "${backend}" == firewalld ]]; then
        changeFirewalldPortHopping add "${zone}" "${start}" "${end}" "${targetPort}" || status=1
    else
        mv "${file}.${extension}.tmp" "${file}.${extension}" || status=1
        if [[ "${status}" == 0 ]]; then
            if [[ "${backend}" == nftables ]]; then
                nft -f "${file}.nft" || status=1
            else
                /bin/sh "${file}.iptables" add || status=1
            fi
        fi
        if [[ "${status}" == 0 ]]; then
            installPortHoppingService || status=1
        fi
    fi
    if ((status != 0)); then
        deletePortHoppingRules "${type}" '' '' "${targetPort}" || return 1
        rm -f "${file}.nft.tmp" "${file}.iptables.tmp"
        return 1
    fi
}

# Delete legacy iptables rules from highest index down, preserving unrelated rules.
deleteLegacyPortHopping() {
    local type=$1 targetPort=$2 backend=$3 start=$4 end=$5 tool rules lines line
    for tool in iptables ip6tables; do
        [[ "${backend}" == legacy-iptables ]] || break
        command -v "${tool}" >/dev/null 2>&1 || continue
        rules=$("${tool}" -w -t nat -L PREROUTING -n --line-numbers 2>/dev/null) || return 1
        lines=$(echo "${rules}" | awk -v tag="mack-a_${type}_portHopping" '{for(i=2;i<=NF;i++) if($i==tag) {print $1;break}}' | sort -rn)
        while read -r line; do
            [[ -n "${line}" ]] || continue
            "${tool}" -w -t nat -D PREROUTING "${line}" || return 1
        done <<<"${lines}"
    done
    if [[ "${backend}" == legacy-iptables ]] && command -v netfilter-persistent >/dev/null 2>&1; then
        netfilter-persistent save || return 1
    fi
    if [[ "${backend}" == legacy-firewalld ]]; then
        local zone mode spec saved
        zone=$(firewall-cmd --get-default-zone) || return 1
        for mode in runtime permanent; do
            local options=(--zone="${zone}")
            [[ "${mode}" != permanent ]] || options+=(--permanent)
            saved=$(firewall-cmd "${options[@]}" --list-forward-ports) || return 1
            for spec in ${saved}; do
                if [[ "${spec}" =~ ^port=([0-9]+):proto=udp:toport=([0-9]+):toaddr=$ ]] && [[ "${BASH_REMATCH[2]}" == "${targetPort}" ]] && ((BASH_REMATCH[1] >= start && BASH_REMATCH[1] <= end)); then
                    firewall-cmd "${options[@]}" --remove-forward-port="${spec}" >/dev/null || return 1
                fi
            done
        done
    fi
}

deletePortHoppingRules() {
    local type=$1 targetPort=$4
    local hoppingBackend hoppingStart hoppingEnd hoppingTarget hoppingInterval hoppingFamilies hoppingZone
    local file="/etc/v2ray-agent/port-hopping/${type}"
    [[ "${type}" == hysteria2 || "${type}" == tuic ]] || return 1
    if [[ -f "${file}.json" ]]; then
        loadPortHoppingConfig "${type}" "${targetPort}" || return 1
        case "${hoppingBackend}" in
        nftables)
            local tables
            tables=$(nft list tables) || return 1
            if echo "${tables}" | grep -qx "table inet v2ray_agent_${type}"; then
                nft delete table inet "v2ray_agent_${type}" || return 1
            fi
            ;;
        iptables)
            [[ -f "${file}.iptables" ]] && /bin/sh "${file}.iptables" delete || return 1
            # netfilter-persistent may have saved these rules after another action.
            if command -v netfilter-persistent >/dev/null 2>&1; then
                netfilter-persistent save || return 1
            fi
            ;;
        firewalld)
            changeFirewalldPortHopping delete "${hoppingZone}" "${hoppingStart}" "${hoppingEnd}" "${hoppingTarget}" || return 1
            ;;
        legacy-iptables | legacy-firewalld)
            deleteLegacyPortHopping "${type}" "${hoppingTarget}" "${hoppingBackend}" "${hoppingStart}" "${hoppingEnd}" || return 1
            ;;
        esac
        rm -f "${file}.json" "${file}.nft" "${file}.iptables" || return 1
    else
        if loadPortHoppingConfig "${type}" "${targetPort}"; then
            # Save a deletion checkpoint: runtime removal may succeed while saving
            # persistent rules fails. The next attempt must still finish cleanup.
            mkdir -p /etc/v2ray-agent/port-hopping && chmod 700 /etc/v2ray-agent/port-hopping || return 1
            jq -n --arg backend "${hoppingBackend}" --arg zone "${hoppingZone}" \
                --argjson start "${hoppingStart}" --argjson endPort "${hoppingEnd}" --argjson target "${hoppingTarget}" \
                '{backend:$backend,start:$start,end:$endPort,target:$target,interval:60,zone:$zone,families:"4"}' >"${file}.json.tmp" &&
                mv "${file}.json.tmp" "${file}.json" || return 1
            deletePortHoppingRules "${type}" '' '' "${targetPort}"
            return $?
        fi
    fi
    cleanupPortHoppingService
}

removeAllPortHopping() {
    deletePortHoppingRules hysteria2 '' '' "${xrayHysteria2Port:-${singBoxHysteria2Port}}" &&
        deletePortHoppingRules tuic '' '' "${singBoxTuicPort}"
}

buildSingBoxHysteria2Node() {
    local port=$1 email=$2 password=$3
    local listenPort=0
    if [[ "${port}" =~ ^[0-9]+$ ]] && ((10#${port} >= 1 && 10#${port} <= 65535)); then
        listenPort=$((10#${port}))
    elif [[ "${hysteriaPort:-}" =~ ^[0-9]+$ ]] && ((10#${hysteriaPort} >= 1 && 10#${hysteriaPort} <= 65535)); then
        listenPort=$((10#${hysteriaPort}))
    elif ! [[ "${port}" == *-* ]]; then
        echoContent red " ---> Hysteria2 端口参数无效: ${port}" >&2
        return 1
    fi
    local up="${hysteria2ClientUploadSpeed:-0}" down="${hysteria2ClientDownloadSpeed:-0}"
    [[ "${up}" =~ ^[0-9]+([.][0-9]+)?$ ]] || up=0
    [[ "${down}" =~ ^[0-9]+([.][0-9]+)?$ ]] || down=0
    jq -n --arg port "${port}" --arg tag "${email}" --arg password "${password}" --arg host "${currentHost}" \
        --argjson listenPort "${listenPort}" --argjson up "${up}" \
        --argjson down "${down}" --arg interval "${hysteria2HopInterval:-60}s" \
        '{tag:$tag,type:"hysteria2",server:$host} +
        (if $up > 0 then {up_mbps:$up} else {} end) +
        (if $down > 0 then {down_mbps:$down} else {} end) +
        {password:$password,tls:{enabled:true,server_name:$host,alpn:["h3"]}} +
        (if $port | contains("-") then {server_ports:[($port | sub("-"; ":"))],hop_interval:$interval} else {server_port:$listenPort} end)'
}

# 端口跳跃
addPortHopping() {
    local type=$1 targetPort=$2 range interval=60
    local hoppingBackend hoppingStart hoppingEnd hoppingTarget hoppingInterval hoppingFamilies hoppingZone
    if [[ -e "/etc/v2ray-agent/port-hopping/${type}.json" ]] || loadPortHoppingConfig "${type}" "${targetPort}"; then
        echoContent red " ---> 已添加端口跳跃，请删除后重新添加"
        return 1
    fi
    echoContent yellow "请输入端口跳跃范围，例如30000-31000（允许30000-40000）"
    read -r -p "范围:" range
    if [[ ! "${range}" =~ ^[0-9]{5}-[0-9]{5}$ ]]; then
        echoContent red " ---> 范围不合法"
        return 1
    fi
    local start=${range%-*} end=${range#*-}
    if ! validPortHoppingConfig "${type}" "${start}" "${end}" "${targetPort}" || ((10#${start} < 30000 || 10#${end} > 40000)); then
        echoContent red " ---> 范围不合法或未安装对应协议"
        return 1
    fi
    if [[ "${type}" == hysteria2 ]]; then
        read -r -p "跳跃间隔（秒，默认60，最小5）:" interval
        interval=${interval:-60}
        if ! validPortHoppingConfig "${type}" "${start}" "${end}" "${targetPort}" "${interval}"; then
            echoContent red " ---> 跳跃间隔应为5-86400秒"
            return 1
        fi
    fi
    if ! portHoppingBackend >/dev/null; then
        if [[ -n "${installType}" ]] && ! command -v nft >/dev/null 2>&1; then
            ${installType} nftables || return 1
        fi
    fi
    if ! createPortHoppingRules "${type}" "${start}" "${end}" "${targetPort}" "${interval}"; then
        echoContent red " ---> 添加失败，请检查防火墙、开机服务以及端口范围是否重叠"
        return 1
    fi
    echoContent green " ---> 端口跳跃添加成功，范围: ${start}-${end}"
    echoContent yellow " ---> 请在云服务器安全组开放该范围的UDP端口，客户端更新订阅后生效"
}

portHoppingMenu() {
    local type=$1 targetPort selectPortHoppingStatus
    case "${type}" in
    hysteria2)
        readSingBoxConfig || return 1
        targetPort=${hysteriaPort}
        ;;
    tuic) targetPort=${singBoxTuicPort} ;;
    *) return 1 ;;
    esac
    echoContent skyBlue "\n======================= 端口跳跃管理 (${type}) ======================="
    local hoppingBackend hoppingStart hoppingEnd hoppingTarget hoppingInterval hoppingFamilies hoppingZone
    if loadPortHoppingConfig "${type}" "${targetPort}"; then
        echoContent green "  当前状态 : 已启用 (${hoppingStart}-${hoppingEnd} -> 端口 ${hoppingTarget} | ${hoppingBackend})"
    else
        echoContent yellow "  当前状态 : 未设置端口跳跃 (当前监听端口: ${targetPort})"
    fi
    echoContent red "================================================================"
    echoContent yellow "  1. 添加端口跳跃"
    echoContent yellow "  2. 删除端口跳跃"
    echoContent yellow "  3. 查看端口跳跃详情"
    if [[ "${type}" == "tuic" ]]; then
        echoContent skyBlue "  0. 返回 TUIC 协议管理"
    else
        echoContent skyBlue "  0. 返回协议与端口管理"
    fi
    echoContent red "================================================================"
    read -r -p "请选择 [0-3]: " selectPortHoppingStatus
    case "${selectPortHoppingStatus}" in
    0 | "")
        if [[ "${type}" == "tuic" ]]; then
            manageTuic
        else
            protocolPortMenu
        fi
        return 0
        ;;
    1)
        if addPortHopping "${type}" "${targetPort}"; then
            readPortHopping "${type}" "${targetPort}"
            readNginxSubscribe
            if [[ -n "${subscribePort}" ]]; then
                subscribe false
            fi
        fi
        read -r -p "按回车键返回端口跳跃管理..." _
        portHoppingMenu "${type}"
        ;;
    2)
        if deletePortHoppingRules "${type}" '' '' "${targetPort}"; then
            echoContent green " ---> 删除成功"
            readPortHopping "${type}" "${targetPort}"
            readNginxSubscribe
            if [[ -n "${subscribePort}" ]]; then
                subscribe false
            fi
        else
            echoContent red " ---> 删除失败，已保留配置以便重试"
        fi
        read -r -p "按回车键返回端口跳跃管理..." _
        portHoppingMenu "${type}"
        ;;
    3)
        if loadPortHoppingConfig "${type}" "${targetPort}"; then
            echoContent green " ---> 当前范围: ${hoppingStart}-${hoppingEnd}，转发端口: ${hoppingTarget}，防火墙: ${hoppingBackend}"
            [[ "${type}" != hysteria2 ]] || echoContent green " ---> 跳跃间隔: ${hoppingInterval}秒"
        else
            echoContent yellow " ---> 未设置端口跳跃"
        fi
        read -r -p "按回车键返回端口跳跃管理..." _
        portHoppingMenu "${type}"
        ;;
    *)
        echoContent red " ---> 输入编号无效，请重新输入 [0-3]"
        portHoppingMenu "${type}"
        ;;
    esac
}

refreshHysteria2Subscriptions() {
    readInstallType
    readInstallProtocolType
    readConfigHostPathUUID >/dev/null 2>&1
    readCustomPort >/dev/null 2>&1
    readSingBoxConfig >/dev/null 2>&1
    readNginxSubscribe
    if [[ -n "${subscribePort}" && -s "/etc/v2ray-agent/subscribe_local/subscribeSalt" ]]; then
        echoContent skyBlue " ---> 正在同步刷新订阅链接..."
        if ! subscribe false false >/dev/null 2>&1; then
            echoContent red " ---> 订阅刷新失败，请手动执行【账号与订阅管理 -> 生成/更新订阅】"
            return 1
        fi
        echoContent green " ---> 远程与本地订阅已自动刷新"
    else
        showAccounts 1 >/dev/null 2>&1 || true
        echoContent green " ---> 本地账号分享配置已刷新（可在主菜单「账号与订阅管理」查看）"
    fi
}

applyHysteria2Bandwidth() {
    local downSpeed=${1:-0} upSpeed=${2:-0}
    hysteria2ClientDownloadSpeed="${downSpeed}"
    hysteria2ClientUploadSpeed="${upSpeed}"
    readInstallType
    readInstallProtocolType

    if [[ "${coreInstallType}" == "1" && -f "${configPath}06_hysteria2_inbounds.json" ]]; then
        saveXrayHysteria2Network || {
            echoContent red " ---> 保存 Xray Hysteria2 带宽配置失败"
            return 1
        }
        local xrayHy2File="${configPath}06_hysteria2_inbounds.json"
        local preBackup rc=0
        preBackup=$(mktemp "${TMPDIR:-/tmp}/v2ray-agent-hy2bak.XXXXXX") || return 1
        cp -p "${xrayHy2File}" "${preBackup}" || {
            rm -f "${preBackup}"
            return 1
        }
        syncXrayHysteria2InboundBandwidth "${downSpeed}" "${upSpeed}" || rc=$?
        if [[ ${rc} -eq 2 ]]; then
            rm -f "${preBackup}"
            echoContent yellow " ---> 当前 Xray-core 版本不支持 finalmask.quicParams，服务端继续保持 BBR，仅同步客户端订阅配置"
        elif [[ ${rc} -ne 0 ]]; then
            cp -p "${preBackup}" "${xrayHy2File}" >/dev/null 2>&1
            rm -f "${preBackup}"
            echoContent red " ---> 更新 Xray Hysteria2 带宽配置失败，已回滚原配置"
            return 1
        else
            if ! cmp -s "${preBackup}" "${xrayHy2File}"; then
                echoContent skyBlue " ---> 正在热重载 Xray-core 服务..."
                if ! reloadCore transaction xray; then
                    cp -p "${preBackup}" "${xrayHy2File}" >/dev/null 2>&1
                    reloadCore transaction xray >/dev/null 2>&1
                    rm -f "${preBackup}"
                    echoContent red " ---> Xray-core 重载失败，已自动回滚原配置"
                    return 1
                fi
            fi
            rm -f "${preBackup}"
        fi
    elif [[ -n "${singBoxConfigPath}" && -f "${singBoxConfigPath}06_hysteria2_inbounds.json" ]]; then
        local sbHy2File="${singBoxConfigPath}06_hysteria2_inbounds.json"
        local preBackup rc=0
        preBackup=$(mktemp "${TMPDIR:-/tmp}/v2ray-agent-sbhy2bak.XXXXXX") || return 1
        cp -p "${sbHy2File}" "${preBackup}" || {
            rm -f "${preBackup}"
            return 1
        }
        syncSingBoxHysteria2InboundBandwidth "${sbHy2File}" "${downSpeed}" "${upSpeed}" || rc=$?
        if [[ ${rc} -ne 0 ]]; then
            cp -p "${preBackup}" "${sbHy2File}" >/dev/null 2>&1
            rm -f "${preBackup}"
            echoContent red " ---> sing-box Hysteria2 配置校验失败，已保留原配置"
            return 1
        fi
        if [[ -f "${singBoxConfigPath}hysteria2.json" ]]; then
            syncSingBoxHysteria2InboundBandwidth "${singBoxConfigPath}hysteria2.json" "${downSpeed}" "${upSpeed}" no_test || true
        fi
        if ! cmp -s "${preBackup}" "${sbHy2File}"; then
            echoContent skyBlue " ---> 正在热重载 sing-box 服务..."
            if ! reloadCore transaction sing-box; then
                cp -p "${preBackup}" "${sbHy2File}" >/dev/null 2>&1
                reloadCore transaction sing-box >/dev/null 2>&1
                rm -f "${preBackup}"
                echoContent red " ---> sing-box 重载失败，已自动回滚原配置"
                return 1
            fi
        fi
        rm -f "${preBackup}"
    else
        echoContent red " ---> 未找到可用的 Hysteria2 入站配置文件"
        return 1
    fi

    refreshHysteria2Subscriptions || return 1
    echoContent green "\n ---> Hysteria2 带宽策略已更新为: $(formatHysteria2SpeedLabel "${downSpeed}" "${upSpeed}")"
    if ! isHysteria2SpeedSet "${downSpeed}" && ! isHysteria2SpeedSet "${upSpeed}"; then
        echoContent yellow " ---> 客户端更新订阅后，mihomo / sing-box / Xray 均将走 BBR 自适应拥塞控制"
    else
        echoContent yellow " ---> 客户端更新订阅后生效（非 0 方向采用 Brutal，填 0 方向采用 BBR）"
    fi
}

manageHysteriaPortHopping() {
    readInstallType
    readInstallProtocolType
    if ! echo "${currentInstallProtocolType}" | grep -q ',6,'; then
        echoContent yellow " ---> 未检测到Hysteria2入站"
        read -r -p "按回车键返回协议与端口管理..." _
        protocolPortMenu
        return 0
    fi
    readSingBoxConfig || {
        read -r -p "按回车键返回协议与端口管理..." _
        protocolPortMenu
        return 0
    }
    local targetPort=${hysteriaPort}
    local ownerCore="Xray-core"
    if [[ "${coreInstallType}" == "2" || ! -f "${configPath}06_hysteria2_inbounds.json" ]]; then
        ownerCore="sing-box"
    fi

    echoContent skyBlue "\n======================= Hysteria2 管理 ======================="
    echoContent green  "  承载核心 : ${ownerCore}  |  当前监听: UDP ${targetPort}"
    echoContent green  "  期望带宽 : $(formatHysteria2SpeedLabel "${hysteria2ClientDownloadSpeed}" "${hysteria2ClientUploadSpeed}")"
    echoContent red "================================================================"
    echoContent yellow "  1. 启用端口跳跃   (多端口随机轮换抗 UDP QoS)"
    echoContent yellow "  2. 移除端口跳跃   (恢复单端口直连监听)"
    echoContent yellow "  3. 查看跳跃详情   (查看转发规则与跳跃间隔)"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent green  "  4. 自定义期望带宽 (设置上/下行 Mbps，填 0 走 BBR)"
    echoContent green  "  5. 一键切换纯 BBR (设为 0/0 不限速，客户端与服务端均走 BBR)"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent skyBlue "  0. 返回协议与端口管理"
    echoContent red "================================================================"
    local selectHy2Action
    read -r -p "请选择 [0-5]: " selectHy2Action
    case "${selectHy2Action}" in
    0 | "")
        protocolPortMenu
        ;;
    1)
        if addPortHopping hysteria2 "${targetPort}"; then
            readPortHopping hysteria2 "${targetPort}"
            refreshHysteria2Subscriptions
        fi
        read -r -p "按回车键返回 Hysteria2 管理..." _
        manageHysteriaPortHopping
        ;;
    2)
        if deletePortHoppingRules hysteria2 '' '' "${targetPort}"; then
            echoContent green " ---> 删除成功"
            readPortHopping hysteria2 "${targetPort}"
            refreshHysteria2Subscriptions
        else
            echoContent red " ---> 删除失败，已保留配置以便重试"
        fi
        read -r -p "按回车键返回 Hysteria2 管理..." _
        manageHysteriaPortHopping
        ;;
    3)
        local hoppingBackend hoppingStart hoppingEnd hoppingTarget hoppingInterval hoppingFamilies hoppingZone
        if loadPortHoppingConfig hysteria2 "${targetPort}"; then
            echoContent green " ---> 当前范围: ${hoppingStart}-${hoppingEnd}，转发端口: ${hoppingTarget}，防火墙: ${hoppingBackend}"
            echoContent green " ---> 跳跃间隔: ${hoppingInterval}秒"
        else
            echoContent yellow " ---> 未设置端口跳跃 (当前单端口监听 UDP ${targetPort})"
        fi
        read -r -p "按回车键返回 Hysteria2 管理..." _
        manageHysteriaPortHopping
        ;;
    4)
        initHysteria2Network "${hysteria2ClientDownloadSpeed:-100}" "${hysteria2ClientUploadSpeed:-50}"
        applyHysteria2Bandwidth "${hysteria2ClientDownloadSpeed}" "${hysteria2ClientUploadSpeed}"
        read -r -p "按回车键返回 Hysteria2 管理..." _
        manageHysteriaPortHopping
        ;;
    5)
        applyHysteria2Bandwidth 0 0
        read -r -p "按回车键返回 Hysteria2 管理..." _
        manageHysteriaPortHopping
        ;;
    *)
        echoContent red " ---> 输入编号无效，请重新输入 [0-5]"
        manageHysteriaPortHopping
        ;;
    esac
}

# 初始化tuic端口
initTuicPort() {
    readSingBoxConfig
    if [[ -n "${tuicPort}" ]]; then
        read -r -p "读取到上次安装时的端口，是否使用上次安装时的端口？[y/n]:" historyTuicPortStatus
        if [[ "${historyTuicPortStatus}" == "y" ]]; then
            echoContent yellow "\n ---> 端口: ${tuicPort}"
        else
            tuicPort=
        fi
    fi

    if [[ -z "${tuicPort}" ]]; then
        echoContent yellow "请输入Tuic端口[回车随机10000-30000]，不可与其他服务重复"
        read -r -p "端口:" tuicPort
        if [[ -z "${tuicPort}" ]]; then
            tuicPort=$((RANDOM % 20001 + 10000))
        fi
    fi
    if [[ -z ${tuicPort} ]]; then
        echoContent red " ---> 端口不可为空"
        initTuicPort "$2"
    elif ((tuicPort < 1 || tuicPort > 65535)); then
        echoContent red " ---> 端口不合法"
        initTuicPort "$2"
    fi
    echoContent green "\n ---> 端口: ${tuicPort}"
    allowPort "${tuicPort}"
    allowPort "${tuicPort}" "udp"
}

# 初始化tuic的协议
initTuicProtocol() {
    if [[ -n "${tuicAlgorithm}" && -z "${lastInstallationConfig}" ]]; then
        read -r -p "读取到上次使用的算法，是否使用 ？[y/n]:" historyTuicAlgorithm
        if [[ "${historyTuicAlgorithm}" != "y" ]]; then
            tuicAlgorithm=
        else
            echoContent yellow "\n ---> 算法: ${tuicAlgorithm}\n"
        fi
    elif [[ -n "${tuicAlgorithm}" && -n "${lastInstallationConfig}" ]]; then
        echoContent yellow "\n ---> 算法: ${tuicAlgorithm}\n"
    fi

    if [[ -z "${tuicAlgorithm}" ]]; then

        echoContent skyBlue "\n请选择算法类型"
        echoContent red "=============================================================="
        echoContent yellow "1.bbr(默认)"
        echoContent yellow "2.cubic"
        echoContent yellow "3.new_reno"
        echoContent red "=============================================================="
        read -r -p "请选择:" selectTuicAlgorithm
        case ${selectTuicAlgorithm} in
        1)
            tuicAlgorithm="bbr"
            ;;
        2)
            tuicAlgorithm="cubic"
            ;;
        3)
            tuicAlgorithm="new_reno"
            ;;
        *)
            tuicAlgorithm="bbr"
            ;;
        esac
        echoContent yellow "\n ---> 算法: ${tuicAlgorithm}\n"
    fi
}

# 初始化tuic配置
#initTuicConfig() {
#    echoContent skyBlue "\n进度 $1/${totalProgress} : 初始化Tuic配置"
#
#    initTuicPort
#    initTuicProtocol
#    cat <<EOF >/etc/v2ray-agent/tuic/conf/config.json
#{
#    "server": "[::]:${tuicPort}",
#    "users": $(initXrayClients 9),
#    "certificate": "/etc/v2ray-agent/tls/${currentHost}.crt",
#    "private_key": "/etc/v2ray-agent/tls/${currentHost}.key",
#    "congestion_control":"${tuicAlgorithm}",
#    "alpn": ["h3"],
#    "log_level": "warn"
#}
#EOF
#}

# 添加sing-box路由规则
addSingBoxRouteRule() {
    local outboundTag=$1
    # 域名列表
    local domainList=$2
    # 路由文件名称
    local routingName=$3
    local writeMode=${4:-ask}
    # 读取上次安装内容
    local shouldMergeHistory=false
    if [[ "${writeMode}" == "append" ]]; then
        shouldMergeHistory=true
    elif [[ "${writeMode}" != "overwrite" ]]; then
        if [[ -f "${singBoxConfigPath}${routingName}.domains" || -f "${singBoxConfigPath}${routingName}.json" ]]; then
            read -r -p "读取到上次的配置，是否保留 ？[y/n]:" historyRouteStatus
            if [[ "${historyRouteStatus}" == "y" ]]; then
                shouldMergeHistory=true
            fi
        fi
    fi
    if [[ "${shouldMergeHistory}" == "true" ]]; then
        if [[ -f "${singBoxConfigPath}${routingName}.domains" ]]; then
            local savedDomains
            savedDomains=$(paste -sd ',' "${singBoxConfigPath}${routingName}.domains" 2>/dev/null)
            if [[ -n "${savedDomains}" ]]; then
                domainList="${domainList},${savedDomains}"
            fi
        elif [[ -f "${singBoxConfigPath}${routingName}.json" ]]; then
            domainList="${domainList},$(jq -rc '.route.rules[0].rule_set[]?' "${singBoxConfigPath}${routingName}.json" 2>/dev/null | sed -E "s/_${routingName}\$//" | awk -F "[_]" '{print $1}' | paste -sd ',')"
            domainList="${domainList},$(jq -rc '.route.rules[0].domain_regex[]?' "${singBoxConfigPath}${routingName}.json" 2>/dev/null | sed -E 's/^\.\*//; s/\.\*$//; s/^\^\(\[a-zA-Z0-9_-\]\+\\\.\)\*//; s/\\//g; s/\.+$//' | paste -sd ',')"
        fi
    fi
    domainList=$(echo "${domainList}" | tr ',' '\n' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; s/\.+$//' | grep -v '^$' | awk '!seen[$0]++' | paste -sd ',')
    local rules=
    rules=$(initSingBoxRules "${domainList}" "${routingName}")
    # domain精确匹配规则
    local domainRules=
    domainRules=$(echo "${rules}" | jq .domainRules)

    # ruleSet规则集
    local ruleSet=
    ruleSet=$(echo "${rules}" | jq .ruleSet)

    # ruleSet规则tag
    local ruleSetTag=[]
    if [[ "$(echo "${ruleSet}" | jq '.|length')" != "0" ]]; then
        ruleSetTag=$(echo "${ruleSet}" | jq '.|map(.tag)')
    fi

    local ruleActionBlock=""
    if echo "${outboundTag}" | grep -q "block"; then
        ruleActionBlock="\"action\": \"reject\""
    else
        ruleActionBlock="\"action\": \"route\", \"outbound\": \"${outboundTag}\""
    fi

    local wgResolveRule=""
    if [[ "${outboundTag}" == "wireguard_endpoints_IPv4" ]]; then
        wgResolveRule="{\"rule_set\":${ruleSetTag},\"domain_regex\":${domainRules},\"action\":\"resolve\",\"strategy\":\"ipv4_only\"},"
    elif [[ "${outboundTag}" == "wireguard_endpoints_IPv6" ]]; then
        wgResolveRule="{\"rule_set\":${ruleSetTag},\"domain_regex\":${domainRules},\"action\":\"resolve\",\"strategy\":\"ipv6_only\"},"
    fi

    if [[ -n "${singBoxConfigPath}" ]]; then
        cat <<EOF >"${singBoxConfigPath}${routingName}.json"
{
  "route": {
    "rules": [
      ${wgResolveRule}
      {
        "rule_set":${ruleSetTag},
        "domain_regex":${domainRules},
        ${ruleActionBlock}
      }
    ],
    "rule_set":${ruleSet}
  }
}
EOF
        if jq 'if .route.rule_set == [] then del(.route.rule_set) else . end' "${singBoxConfigPath}${routingName}.json" >"${singBoxConfigPath}${routingName}_tmp.json" &&
            mv "${singBoxConfigPath}${routingName}_tmp.json" "${singBoxConfigPath}${routingName}.json"; then
            if [[ -n "${domainList}" ]]; then
                echo "${domainList}" | tr ',' '\n' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; s/\.+$//' | grep -v '^$' | awk '!seen[$0]++' >"${singBoxConfigPath}${routingName}.domains"
            else
                rm -f "${singBoxConfigPath}${routingName}.domains"
            fi
        else
            rm -f "${singBoxConfigPath}${routingName}_tmp.json"
            return 1
        fi
    fi

}

# 移除sing-box route rule
removeSingBoxRouteRule() {
    local outboundTag=$1
    if [[ -f "${singBoxConfigPath}${outboundTag}_route.json" ]]; then
        jqUpdateJsonFile "${singBoxConfigPath}${outboundTag}_route.json" --arg tag "${outboundTag}" 'del(.route.rules[] | select((.outbound == $tag) or (.action == "reject" and ($tag | test("block"))) or (.action == "resolve" and ($tag | startswith("wireguard_endpoints_")))))' || return 1
    fi
    rm -f "${singBoxConfigPath}${outboundTag}_route.domains"
}

# 添加sing-box出站
addSingBoxOutbound() {
    local tag=$1
    local type="ipv4"
    local detour=$2
    if echo "${tag}" | grep -q "IPv6"; then
        type=ipv6
    fi
    if [[ -n "${detour}" ]]; then
        cat <<EOF >"${singBoxConfigPath}${tag}.json"
{
     "outbounds": [
        {
             "type": "direct",
             "tag": "${tag}",
             "detour": "${detour}",
             "domain_resolver": {
                 "server": "local",
                 "strategy": "${type}_only"
             }
        }
    ]
}
EOF
    elif echo "${tag}" | grep -q "direct"; then

        cat <<EOF >"${singBoxConfigPath}${tag}.json"
{
     "outbounds": [
        {
             "type": "direct",
             "tag": "${tag}"
        }
    ]
}
EOF
    elif echo "${tag}" | grep -q "block"; then
        # 新版 sing-box 1.11+ 已废弃 type: "block" 出站，阻断统一由路由规则 action: "reject" 处理
        rm -f "${singBoxConfigPath}${tag}.json" >/dev/null 2>&1
        return 0
    else
        cat <<EOF >"${singBoxConfigPath}${tag}.json"
{
     "outbounds": [
        {
             "type": "direct",
             "tag": "${tag}",
             "domain_resolver": {
                 "server": "local",
                 "strategy": "${type}_only"
             }
        }
    ]
}
EOF
    fi
}

# 添加Xray-core 出站
addXrayOutbound() {
    local tag=$1 dir=${2:-/etc/v2ray-agent/xray/conf}
    local domainStrategy=

    if echo "${tag}" | grep -q "IPv4"; then
        domainStrategy="ForceIPv4"
    elif echo "${tag}" | grep -q "IPv6"; then
        domainStrategy="ForceIPv6"
    fi

    if [[ -n "${domainStrategy}" && "${tag}" != wireguard_out_* ]]; then
        cat <<EOF >"${dir}/${tag}.json" || return 1
{
    "outbounds":[
        {
            "protocol":"freedom",
            "settings":{
                "domainStrategy":"${domainStrategy}"
            },
            "tag":"${tag}"
        }
    ]
}
EOF
    fi
    # direct
    if echo "${tag}" | grep -q "direct"; then
        cat <<EOF >"${dir}/${tag}.json" || return 1
{
    "outbounds":[
        {
            "protocol":"freedom",
            "settings": {
                "domainStrategy":"UseIP"
            },
            "tag":"${tag}"
        }
    ]
}
EOF
    fi
    # blackhole
    if echo "${tag}" | grep -q "blackhole"; then
        cat <<EOF >"${dir}/${tag}.json" || return 1
{
    "outbounds":[
        {
            "protocol":"blackhole",
            "tag":"${tag}"
        }
    ]
}
EOF
    fi
    # socks5 outbound
    if echo "${tag}" | grep -q "socks5"; then
        cat <<EOF >"${dir}/${tag}.json" || return 1
{
  "outbounds": [
    {
      "protocol": "socks",
      "tag": "${tag}",
      "settings": {
        "servers": [
          {
            "address": "${socks5RoutingOutboundIP}",
            "port": ${socks5RoutingOutboundPort},
            "users": [
              {
                "user": "${socks5RoutingOutboundUserName}",
                "pass": "${socks5RoutingOutboundPassword}"
              }
            ]
          }
        ]
      }
    }
  ]
}
EOF
    fi
    if echo "${tag}" | grep -q "wireguard_out_IPv4"; then
        cat <<EOF >"${dir}/${tag}.json" || return 1
{
  "outbounds": [
    {
      "protocol": "wireguard",
      "targetStrategy": "ForceIPv4",
      "settings": {
        "secretKey": "${secretKeyWarpReg}",
        "address": [
          "${address}"
        ],
        "peers": [
          {
            "publicKey": "${publicKeyWarpReg}",
            "allowedIPs": [
              "0.0.0.0/0",
              "::/0"
            ],
            "endpoint": "162.159.192.1:2408"
          }
        ],
        "reserved": ${reservedWarpReg},
        "mtu": 1280,
        "noKernelTun": true
      },
      "tag": "${tag}"
    }
  ]
}
EOF
    fi
    if echo "${tag}" | grep -q "wireguard_out_IPv6"; then
        cat <<EOF >"${dir}/${tag}.json" || return 1
{
  "outbounds": [
    {
      "protocol": "wireguard",
      "targetStrategy": "ForceIPv6",
      "settings": {
        "secretKey": "${secretKeyWarpReg}",
        "address": [
          "${address}"
        ],
        "peers": [
          {
            "publicKey": "${publicKeyWarpReg}",
            "allowedIPs": [
              "0.0.0.0/0",
              "::/0"
            ],
            "endpoint": "162.159.192.1:2408"
          }
        ],
        "reserved": ${reservedWarpReg},
        "mtu": 1280,
        "noKernelTun": true
      },
      "tag": "${tag}"
    }
  ]
}
EOF
    fi
    if echo "${tag}" | grep -q "vmess-out"; then
        cat <<EOF >"${dir}/${tag}.json" || return 1
{
  "outbounds": [
    {
      "tag": "${tag}",
      "protocol": "vmess",
      "streamSettings": {
        "network": "ws",
        "security": "tls",
        "tlsSettings": {},
        "wsSettings": {
          "path": "${setVMessWSTLSPath}"
        }
      },
      "mux": {
        "enabled": true,
        "concurrency": 8
      },
      "settings": {
        "vnext": [
          {
            "address": "${setVMessWSTLSAddress}",
            "port": "${setVMessWSTLSPort}",
            "users": [
              {
                "id": "${setVMessWSTLSUUID}",
                "security": "auto",
                "alterId": 0
              }
            ]
          }
        ]
      }
    }
  ]
}
EOF
    fi
}

# 删除 Xray-core出站
removeXrayOutbound() {
    local tag=$1
    if [[ -f "/etc/v2ray-agent/xray/conf/${tag}.json" ]]; then
        rm "/etc/v2ray-agent/xray/conf/${tag}.json" >/dev/null 2>&1
    fi
}
# 移除sing-box配置
removeSingBoxConfig() {

    local tag=$1
    if [[ -f "${singBoxConfigPath}${tag}.json" ]]; then
        rm "${singBoxConfigPath}${tag}.json"
    fi
}

# 初始化wireguard出站信息
addSingBoxWireGuardEndpoints() {
    local type=$1
    local wgStrategy="ipv4_only"
    if [[ "${type}" == "IPv6" ]]; then
        wgStrategy="ipv6_only"
    fi

    readConfigWarpReg || return 1

    cat <<EOF >"${singBoxConfigPath}wireguard_endpoints_${type}.json"
{
     "endpoints": [
        {
            "type": "wireguard",
            "tag": "wireguard_endpoints_${type}",
            "address": [
                "${address}"
            ],
            "private_key": "${secretKeyWarpReg}",
            "domain_resolver": {
                "server": "local",
                "strategy": "${wgStrategy}"
            },
            "peers": [
                {
                  "address": "162.159.192.1",
                  "port": 2408,
                  "public_key": "${publicKeyWarpReg}",
                  "reserved":${reservedWarpReg},
                  "allowed_ips": ["0.0.0.0/0","::/0"]
                }
            ]
        }
    ]
}
EOF
}

# 初始化 sing-box Hysteria2 配置
initSingBoxHysteria2Config() {
    echoContent skyBlue "\n进度 $1/${totalProgress} : 初始化Hysteria2配置"

    initHysteriaPort
    initHysteria2Network

    cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/hysteria2.json
{
    "inbounds": [
        {
            "type": "hysteria2",
            "tag": "hysteria2",
            "listen": "::",
            "listen_port": ${hysteriaPort},
            "users": $(initXrayClients 6),
            "up_mbps":${hysteria2ClientDownloadSpeed},
            "down_mbps":${hysteria2ClientUploadSpeed},
            "tls": {
                "enabled": true,
                "server_name":"${currentHost}",
                "alpn": [
                    "h3"
                ],
                "certificate_path": "/etc/v2ray-agent/tls/${currentHost}.crt",
                "key_path": "/etc/v2ray-agent/tls/${currentHost}.key"
            }
        }
    ]
}
EOF
    syncSingBoxHysteria2InboundBandwidth "/etc/v2ray-agent/sing-box/conf/config/hysteria2.json" "${hysteria2ClientDownloadSpeed}" "${hysteria2ClientUploadSpeed}" no_test || return 1
}

# sing-box Tuic安装
singBoxTuicInstall() {
    if ! echo "${currentInstallProtocolType}" | grep -qE ",0,|,1,|,2,|,3,|,4,|,5,|,6,|,9,|,10,|,13,|,14,"; then
        echoContent red "\n ---> 由于需要依赖证书，如安装Tuic，请先安装带有TLS标识协议"
        return 1
    fi

    totalProgress=5
    installSingBox 1 || return 1
    selectCustomInstallType=",9,"
    initSingBoxConfig custom 2 true || return 1
    installSingBoxService 3 || return 1
    reloadCore
    showAccounts 4
}

# sing-box hy2安装
singBoxHysteria2Install() {
    if ! echo "${currentInstallProtocolType}" | grep -qE ",0,|,1,|,2,|,3,|,4,|,5,|,6,|,9,|,10,|,13,|,14,"; then
        echoContent red "\n ---> 由于需要依赖证书，如安装Hysteria2，请先安装带有TLS标识协议"
        return 1
    fi

    totalProgress=5
    installSingBox 1 || return 1
    selectCustomInstallType=",6,"
    initSingBoxConfig custom 2 true || return 1
    installSingBoxService 3 || return 1
    reloadCore
    showAccounts 4
}

# 初始化sing-box本地DNS解析器
initSingBoxLocalDNSConfig() {
    local singBoxConfigDir="/etc/v2ray-agent/sing-box/conf/config"
    local singBoxDNSConfigPath="${singBoxConfigDir}/dns.json"

    mkdir -p "${singBoxConfigDir}" || return 1
    local file
    # Resolver tags are shared across all fragments, including standalone SOCKS5.
    for file in "${singBoxConfigDir}/"*.json; do
        [[ -f "${file}" ]] || continue
        if jq -e 'any(.dns.servers[]?; .tag == "local")' "${file}" >/dev/null 2>&1; then
            return 0
        fi
    done
    if [[ -f "${singBoxDNSConfigPath}" ]] && jq empty "${singBoxDNSConfigPath}" >/dev/null 2>&1; then
        jq '
          . = (if type == "object" then . else {} end)
          | .dns = (if (.dns | type) == "object" then .dns else {} end)
          | .dns.servers = (if ((.dns.servers | type) == "array" and all(.dns.servers[]?; type == "object")) then .dns.servers else [] end)
          | if any(.dns.servers[]?; .tag == "local") then .
            elif any(.dns.servers[]?; .type == "local" and ((.tag // "") == "")) then
              .dns.servers |= map(if .type == "local" and ((.tag // "") == "") then .tag = "local" else . end)
            else
              .dns.servers += [{"tag": "local", "type": "local"}]
            end
        ' "${singBoxDNSConfigPath}" >"${singBoxDNSConfigPath}.tmp" && mv "${singBoxDNSConfigPath}.tmp" "${singBoxDNSConfigPath}"
    else
        cat <<EOF >"${singBoxDNSConfigPath}"
{
    "dns": {
        "servers": [
            {
                "tag": "local",
                "type": "local"
            }
        ]
    }
}
EOF
    fi
}

# 迁移与修复 sing-box 规则语法（适配 1.11+ / 1.12+ 预览版及 Breaking Changes）
migrateSingBoxConfigs() {
    local singBoxConfigDir="/etc/v2ray-agent/sing-box/conf/config"
    [[ -d "${singBoxConfigDir}" ]] || return 0
    local rfile
    for rfile in "${singBoxConfigDir}/"*.json; do
        [[ -f "${rfile}" ]] || continue
        # 1. 删除已废弃的 type: "block" 出站配置片段
        if jq -e 'any(.outbounds[]?; .type == "block")' "${rfile}" >/dev/null 2>&1; then
            rm -f "${rfile}"
            continue
        fi
        # 2. 将旧路由规则中的 block outbound 转换为现代标准 action: "reject"
        if jq -e 'any(.route.rules[]?; ((.outbound // "") | test("block")) and ((.action // "") != "reject"))' "${rfile}" >/dev/null 2>&1; then
            jq '.route.rules |= map(if ((.outbound // "") | test("block")) then del(.outbound) + {"action": "reject"} else . end)' "${rfile}" >"${rfile}.tmp" &&
                mv -f "${rfile}.tmp" "${rfile}"
        fi
    done
}

# 初始化sing-box远程规则集HTTP客户端
initSingBoxHTTPClientConfig() {
    local singBoxConfigDir="/etc/v2ray-agent/sing-box/conf/config"
    local file clientExists=false

    initSingBoxLocalDNSConfig || return 1
    # Reuse external client definitions; this managed fragment still sets the default.
    for file in "${singBoxConfigDir}/"*.json; do
        [[ -f "${file}" && "${file}" != "${singBoxConfigDir}/00_http_clients.json" ]] || continue
        if jq -e 'any(.http_clients[]?; .tag == "rule_set_http")' "${file}" >/dev/null 2>&1; then
            clientExists=true
            break
        fi
    done
    jq -n --argjson exists "${clientExists}" '
      {route:{default_http_client:"rule_set_http"}} +
      (if $exists then {} else {http_clients:[{tag:"rule_set_http"}]} end)' \
        >"${singBoxConfigDir}/00_http_clients.json.tmp" &&
        mv -f "${singBoxConfigDir}/00_http_clients.json.tmp" "${singBoxConfigDir}/00_http_clients.json"
}

# 合并config
singBoxMergeConfig() (
    local configDir=/etc/v2ray-agent/sing-box/conf
    local tmpDir
    migrateSingBoxConfigs
    if [[ "$1" != preserve ]]; then initSingBoxHTTPClientConfig || return 1; fi
    tmpDir=$(mktemp -d "${configDir}/.merge.XXXXXX") || return 1
    trap 'rm -rf "${tmpDir}"' EXIT
    /etc/v2ray-agent/sing-box/sing-box merge "${tmpDir}/config.json" \
        -C "${configDir}/config/" -D "${configDir}/" >/dev/null 2>&1 &&
        socks5OutboundPrepareSingBoxMerged "${tmpDir}/config.json" "${tmpDir}" &&
        /etc/v2ray-agent/sing-box/sing-box check -c "${tmpDir}/config.json" -D "${configDir}/" >/dev/null 2>&1 &&
        chmod 600 "${tmpDir}/config.json" && mv -f "${tmpDir}/config.json" "${configDir}/config.json"
    local result=$?
    # Rollback can call this function from an EXIT trap; clean up explicitly there too.
    rm -rf "${tmpDir}"
    return "${result}"
)

# 初始化Xray Trojan XTLS 配置文件
#initXrayFrontingConfig() {
#    echoContent red " ---> Trojan暂不支持 xtls-rprx-vision"
#    if [[ -z "${configPath}" ]]; then
#        echoContent red " ---> 未安装，请使用脚本安装"
#        menu
#        exit 0
#    fi
#    if [[ "${coreInstallType}" != "1" ]]; then
#        echoContent red " ---> 未安装可用类型"
#    fi
#    local xtlsType=
#    if echo ${currentInstallProtocolType} | grep -q trojan; then
#        xtlsType=VLESS
#    else
#        xtlsType=Trojan
#    fi
#
#    echoContent skyBlue "\n功能 1/${totalProgress} : 前置切换为${xtlsType}"
#    echoContent red "\n=============================================================="
#    echoContent yellow "# 注意事项\n"
#    echoContent yellow "会将前置替换为${xtlsType}"
#    echoContent yellow "如果前置是Trojan，查看账号时则会出现两个Trojan协议的节点，有一个不可用xtls"
#    echoContent yellow "再次执行可切换至上一次的前置\n"
#
#    echoContent yellow "1.切换至${xtlsType}"
#    echoContent red "=============================================================="
#    read -r -p "请选择:" selectType
#    if [[ "${selectType}" == "1" ]]; then
#
#        if [[ "${xtlsType}" == "Trojan" ]]; then
#
#            local VLESSConfig
#            VLESSConfig=$(cat ${configPath}${frontingType}.json)
#            VLESSConfig=${VLESSConfig//"id"/"password"}
#            VLESSConfig=${VLESSConfig//VLESSTCP/TrojanTCPXTLS}
#            VLESSConfig=${VLESSConfig//VLESS/Trojan}
#            VLESSConfig=${VLESSConfig//"vless"/"trojan"}
#            VLESSConfig=${VLESSConfig//"id"/"password"}
#
#            echo "${VLESSConfig}" | jq . >${configPath}02_trojan_TCP_inbounds.json
#            rm ${configPath}${frontingType}.json
#        elif [[ "${xtlsType}" == "VLESS" ]]; then
#
#            local VLESSConfig
#            VLESSConfig=$(cat ${configPath}02_trojan_TCP_inbounds.json)
#            VLESSConfig=${VLESSConfig//"password"/"id"}
#            VLESSConfig=${VLESSConfig//TrojanTCPXTLS/VLESSTCP}
#            VLESSConfig=${VLESSConfig//Trojan/VLESS}
#            VLESSConfig=${VLESSConfig//"trojan"/"vless"}
#            VLESSConfig=${VLESSConfig//"password"/"id"}
#
#            echo "${VLESSConfig}" | jq . >${configPath}02_VLESS_TCP_inbounds.json
#            rm ${configPath}02_trojan_TCP_inbounds.json
#        fi
#        reloadCore
#    fi
#
#    exit 0
#}

# 初始化sing-box端口
initSingBoxPort() {
    local port=$1
    if [[ -n "${port}" && -z "${lastInstallationConfig}" ]]; then
        read -r -p "读取到上次使用的端口，是否使用 ？[y/n]:" historyPort
        if [[ "${historyPort}" != "y" ]]; then
            port=
        else
            echo "${port}"
            return 0
        fi
    elif [[ -n "${port}" && -n "${lastInstallationConfig}" ]]; then
        echo "${port}"
        return 0
    fi
    while :; do
        read -r -p '请输入自定义端口[需合法]，端口不可重复，[回车]随机端口:' port
        if [[ -z "${port}" ]]; then
            port=$((RANDOM % 50001 + 10000))
        fi
        if [[ "${port}" =~ ^[0-9]{1,5}$ ]] && ((10#${port} >= 1 && 10#${port} <= 65535)); then
            port=$((10#${port}))
            allowPort "${port}" >&2 || true
            allowPort "${port}" "udp" >&2 || true
            echo "${port}"
            return 0
        else
            echoContent red " ---> 端口输入错误（需为 1-65535 的数字）" >&2
        fi
    done
}

# 初始化Xray 配置文件
initXrayConfig() {
    coreInstallType=1
    configPath=/etc/v2ray-agent/xray/conf/
    mkdir -p "${configPath}"
    echoContent skyBlue "\n进度 $2/${totalProgress} : 初始化Xray配置"
    echo
    local uuid=
    local addClientsStatus=
    if [[ -n "${currentUUID}" && -z "${lastInstallationConfig}" ]]; then
        read -r -p "读取到上次用户配置，是否使用上次安装的配置 ？[y/n]:" historyUUIDStatus
        if [[ "${historyUUIDStatus}" == "y" ]]; then
            addClientsStatus=true
            echoContent green "\n ---> 使用成功"
        fi
    elif [[ -n "${currentUUID}" && -n "${lastInstallationConfig}" ]]; then
        addClientsStatus=true
    fi

    if [[ -z "${addClientsStatus}" ]]; then
        while :; do
            echoContent yellow "请输入自定义UUID[需合法]，[回车]随机UUID"
            read -r -p 'UUID:' customUUID

            if [[ -n ${customUUID} ]]; then
                if isValidUUID "${customUUID}"; then
                    uuid=${customUUID}
                    break
                else
                    echoContent red " ---> UUID 格式不合法（需标准 8-4-4-4-12 十六进制），请重新输入"
                fi
            else
                uuid=$(/etc/v2ray-agent/xray/xray uuid)
                break
            fi
        done

        echoContent yellow "\n请输入自定义用户名[需合法]，[回车]随机用户名"
        read -r -p '用户名:' customEmail
        if [[ -z ${customEmail} ]]; then
            customEmail="$(echo "${uuid}" | cut -d "-" -f 1)-VLESS_TCP/TLS_Vision"
        fi
    fi

    if [[ -z "${addClientsStatus}" && -z "${uuid}" ]]; then
        addClientsStatus=
        echoContent red "\n ---> uuid读取错误，随机生成"
        uuid=$(/etc/v2ray-agent/xray/xray uuid)
    fi

    if [[ -n "${uuid}" ]]; then
        currentClients='[{"id":"'${uuid}'","add":"'${add}'","flow":"xtls-rprx-vision","email":"'${customEmail}'"}]'
        echoContent green "\n ${customEmail}:${uuid}"
        echo
    fi

    # log
    if [[ ! -f "/etc/v2ray-agent/xray/conf/00_log.json" ]]; then

        cat <<EOF >/etc/v2ray-agent/xray/conf/00_log.json
{
  "log": {
    "error": "/etc/v2ray-agent/xray/error.log",
    "loglevel": "warning",
    "dnsLog": false
  }
}
EOF
    fi

    if [[ ! -f "/etc/v2ray-agent/xray/conf/12_policy.json" ]]; then

        cat <<EOF >/etc/v2ray-agent/xray/conf/12_policy.json
{
  "policy": {
      "levels": {
          "0": {
              "handshake": $((1 + RANDOM % 4)),
              "connIdle": $((250 + RANDOM % 51))
          }
      }
  }
}
EOF
    fi

    [[ -f "${configPath}z_direct_outbound.json" ]] || addXrayOutbound "z_direct_outbound"
    # dns
    if [[ -n "${3:-}" && ! -f "${configPath}11_dns.json" ]]; then
        printf '%s\n' '{"dns":{"servers":["localhost"]}}' >"${configPath}11_dns.json" || return 1
    fi
    # routing
    # VLESS_TCP_TLS_Vision
    # 回落nginx
    local fallbacksList='{"dest":31300,"xver":1},{"alpn":"h2","dest":31302,"xver":1}'

    # trojan
    if echo "${selectCustomInstallType}" | grep -q ",4," || [[ "$1" == "all" ]]; then
        fallbacksList='{"dest":31296,"xver":1},{"alpn":"h2","dest":31302,"xver":1}'
        cat <<EOF >/etc/v2ray-agent/xray/conf/04_trojan_TCP_inbounds.json
{
"inbounds":[
	{
	  "port": 31296,
	  "listen": "127.0.0.1",
	  "protocol": "trojan",
	  "tag":"trojanTCP",
	  "settings": {
		"clients": $(initXrayClients 4),
		"fallbacks":[
			{
			    "dest":"31300",
			    "xver":1
			}
		]
	  },
	  "streamSettings": {
		"network": "tcp",
		"security": "none",
		"tcpSettings": {
			"acceptProxyProtocol": true
		}
	  }
	}
	]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/xray/conf/04_trojan_TCP_inbounds.json >/dev/null 2>&1
    fi

    # VLESS_WS_TLS
    if echo "${selectCustomInstallType}" | grep -q ",1," || [[ "$1" == "all" ]]; then
        fallbacksList=${fallbacksList}',{"path":"/'${customPath}'ws","dest":31297,"xver":1}'
        cat <<EOF >/etc/v2ray-agent/xray/conf/03_VLESS_WS_inbounds.json
{
"inbounds":[
    {
	  "port": 31297,
	  "listen": "127.0.0.1",
	  "protocol": "vless",
	  "tag":"VLESSWS",
	  "settings": {
		"clients": $(initXrayClients 1),
		"decryption": "none"
	  },
	  "streamSettings": {
		"network": "ws",
		"security": "none",
		"wsSettings": {
		  "acceptProxyProtocol": true,
		  "path": "/${customPath}ws"
		}
	  }
	}
]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/xray/conf/03_VLESS_WS_inbounds.json >/dev/null 2>&1
    fi
    # VLESS_Reality_XHTTP_TLS
    if echo "${selectCustomInstallType}" | grep -q ",12," || [[ "$1" == "all" ]]; then
        initXrayXHTTPort
        initRealityClientServersName || return 1
        initRealityKey
        initRealityMldsa65
        cat <<EOF >/etc/v2ray-agent/xray/conf/12_VLESS_XHTTP_inbounds.json
{
"inbounds":[
    {
	  "port": ${xHTTPort},
	  "listen": "0.0.0.0",
	  "protocol": "vless",
	  "tag":"VLESSRealityXHTTP",
	  "settings": {
		"clients": $(initXrayClients 12),
		"decryption": "none"
	  },
	  "streamSettings": {
		"network": "xhttp",
		"security": "reality",
		"realitySettings": {
            "show": false,
            "target": "${realityServerName}:${realityDomainPort}",
            "xver": 0,
            "serverNames": [
                "${realityServerName}"
            ],
            "privateKey": "${realityPrivateKey}",
            "publicKey": "${realityPublicKey}",
            "mldsa65Seed": "${realityMldsa65Seed}",
            "mldsa65Verify": "${realityMldsa65Verify}",
            "minClientVer": "1.8.2",
            "maxTimeDiff": 70000,
            "shortIds": [
                "",
                "6ba85179e30d4fc2"
            ]
        },
        "xhttpSettings": {
            "host": "${realityServerName}",
            "path": "/${customPath}xHTTP",
            "mode": "auto"
        }
	  }
	}
]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/xray/conf/12_VLESS_XHTTP_inbounds.json >/dev/null 2>&1
    fi
    # VLESS XHTTP TLS tunnel (Xray-only, no Nginx path fronting)
    if echo "${selectCustomInstallType}" | grep -q ",14," || [[ "$1" == "all" ]]; then
        initXrayXHTTPTLSPort

        buildXrayXHTTPTLSConfig "${xHTTPTLSPort}" "${domain}" "${customPath}" "$(initXrayClients 14)" | jq . >"${configPath}14_VLESS_XHTTP_TLS_inbounds.json"
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/xray/conf/14_VLESS_XHTTP_TLS_inbounds.json >/dev/null 2>&1
    fi

    if echo "${selectCustomInstallType}" | grep -q ",6,"; then
        initHysteriaPort
        initHysteria2Network
        saveXrayHysteria2Network || return 1
        cat <<EOF >/etc/v2ray-agent/xray/conf/06_hysteria2_inbounds.json
{
  "inbounds": [{
    "listen": "::",
    "port": ${hysteriaPort},
    "protocol": "hysteria",
    "tag":"hysteria",
    "settings": {
      "version": 2,
      "users": $(initXrayClients 6)
    },
    "streamSettings": {
      "network": "hysteria",
      "security": "tls",
      "tlsSettings": {
        "serverName": "${domain:-${currentHost}}",
        "certificates": [{"certificateFile": "/etc/v2ray-agent/tls/${domain:-${currentHost}}.crt", "keyFile": "/etc/v2ray-agent/tls/${domain:-${currentHost}}.key"}]
      },
      "hysteriaSettings": {
        "version": 2,
        "masquerade": {
          "type": "file",
          "dir": "${nginxStaticPath}"
        }
      }
    }
  }]
}
EOF
        local xrayHy2Rc=0
        syncXrayHysteria2InboundBandwidth "${hysteria2ClientDownloadSpeed}" "${hysteria2ClientUploadSpeed}" || xrayHy2Rc=$?
        if [[ ${xrayHy2Rc} -eq 2 ]]; then
            echoContent yellow " ---> 当前 Xray-core 版本不支持 finalmask.quicParams，服务端继续保持 BBR，仅将期望带宽写入客户端订阅"
        elif [[ ${xrayHy2Rc} -ne 0 ]]; then
            return 1
        fi
    elif [[ -z "$3" ]]; then
        rm -f /etc/v2ray-agent/xray/conf/06_hysteria2_inbounds.json
        rm -f /etc/v2ray-agent/xray/hysteria2_network.json
    fi

    if echo "${selectCustomInstallType}" | grep -q ",3," || [[ "$1" == "all" ]]; then
        fallbacksList=${fallbacksList}',{"path":"/'${customPath}'vws","dest":31299,"xver":1}'
        cat <<EOF >/etc/v2ray-agent/xray/conf/05_VMess_WS_inbounds.json
{
    "inbounds":[
        {
          "listen": "127.0.0.1",
          "port": 31299,
          "protocol": "vmess",
          "tag":"VMessWS",
          "settings": {
            "clients": $(initXrayClients 3)
          },
          "streamSettings": {
            "network": "ws",
            "security": "none",
            "wsSettings": {
              "acceptProxyProtocol": true,
              "path": "/${customPath}vws"
            }
          }
        }
    ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/xray/conf/05_VMess_WS_inbounds.json >/dev/null 2>&1
    fi
    # VLESS_gRPC
    #    if echo "${selectCustomInstallType}" | grep -q ",5," || [[ "$1" == "all" ]]; then
    #        cat <<EOF >/etc/v2ray-agent/xray/conf/06_VLESS_gRPC_inbounds.json
    #{
    #    "inbounds":[
    #        {
    #            "port": 31301,
    #            "listen": "127.0.0.1",
    #            "protocol": "vless",
    #            "tag":"VLESSGRPC",
    #            "settings": {
    #                "clients": $(initXrayClients 5),
    #                "decryption": "none"
    #            },
    #            "streamSettings": {
    #                "network": "grpc",
    #                "grpcSettings": {
    #                    "serviceName": "${customPath}grpc"
    #                }
    #            }
    #        }
    #    ]
    #}
    #EOF
    #    elif [[ -z "$3" ]]; then
    #        rm /etc/v2ray-agent/xray/conf/06_VLESS_gRPC_inbounds.json >/dev/null 2>&1
    #    fi

    # VLESS Vision
    if echo "${selectCustomInstallType}" | grep -q ",0," || [[ "$1" == "all" ]]; then

        cat <<EOF >/etc/v2ray-agent/xray/conf/02_VLESS_TCP_inbounds.json
{
    "inbounds":[
        {
          "port": ${port},
          "protocol": "vless",
          "tag":"VLESSTCP",
          "settings": {
            "clients":$(initXrayClients 0),
            "decryption": "none",
            "fallbacks": [
                ${fallbacksList}
            ]
          },
          "add": "${add}",
          "streamSettings": {
            "network": "tcp",
            "security": "tls",
            "tlsSettings": {
              "rejectUnknownSni": true,
              "minVersion": "1.2",
              "certificates": [
                {
                  "certificateFile": "/etc/v2ray-agent/tls/${domain}.crt",
                  "keyFile": "/etc/v2ray-agent/tls/${domain}.key",
                  "ocspStapling": 3600
                }
              ]
            }
          }
        }
    ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/xray/conf/02_VLESS_TCP_inbounds.json >/dev/null 2>&1
    fi

    # VLESS_TCP/reality
    if echo "${selectCustomInstallType}" | grep -q ",7," || [[ "$1" == "all" ]]; then
        echoContent skyBlue "\n===================== 配置VLESS+Reality =====================\n"

        initXrayRealityPort
        initRealityClientServersName || return 1
        initRealityKey
        initRealityMldsa65
        cat <<EOF >/etc/v2ray-agent/xray/conf/07_VLESS_vision_reality_inbounds.json
{
  "inbounds": [
    {
      "tag": "dokodemo-in-VLESSReality",
      "port": ${realityPort},
      "protocol": "dokodemo-door",
      "settings": {
        "address": "127.0.0.1",
        "port": 45987,
        "network": "tcp"
      },
      "sniffing": {
        "enabled": true,
        "destOverride": [
          "tls"
        ],
        "routeOnly": true
      }
    },
    {
      "listen": "127.0.0.1",
      "port": 45987,
      "protocol": "vless",
      "settings": {
        "clients": $(initXrayClients 7),
        "decryption": "none",
        "fallbacks":[
        ]
      },
      "streamSettings": {
        "network": "tcp",
        "security": "reality",
        "realitySettings": {
          "show": false,
          "target": "${realityServerName}:${realityDomainPort}",
          "xver": 0,
          "serverNames": [
            "${realityServerName}"
          ],
          "privateKey": "${realityPrivateKey}",
          "publicKey": "${realityPublicKey}",
          "mldsa65Seed": "${realityMldsa65Seed}",
          "mldsa65Verify": "${realityMldsa65Verify}",
          "minClientVer": "1.8.2",
          "maxTimeDiff": 70000,
          "shortIds": [
            "",
            "6ba85179e30d4fc2"
          ]
        }
      },
      "sniffing": {
        "enabled": true,
        "destOverride": [
          "http",
          "tls",
          "quic"
        ],
        "routeOnly": true
      }
    }
  ]
}
EOF
        #        cat <<EOF >/etc/v2ray-agent/xray/conf/08_VLESS_vision_gRPC_inbounds.json
        #{
        #  "inbounds": [
        #    {
        #      "port": 31305,
        #      "listen": "127.0.0.1",
        #      "protocol": "vless",
        #      "tag": "VLESSRealityGRPC",
        #      "settings": {
        #        "clients": $(initXrayClients 8),
        #        "decryption": "none"
        #      },
        #      "streamSettings": {
        #            "network": "grpc",
        #            "grpcSettings": {
        #                "serviceName": "grpc",
        #                "multiMode": true
        #            },
        #            "sockopt": {
        #                "acceptProxyProtocol": true
        #            }
        #      }
        #    }
        #  ]
        #}
        #EOF

    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/xray/conf/07_VLESS_vision_reality_inbounds.json >/dev/null 2>&1
        rm /etc/v2ray-agent/xray/conf/08_VLESS_vision_gRPC_inbounds.json >/dev/null 2>&1
    fi
    installSniffing
    addXrayOutbound blackhole_out || return 1
    if [[ -z "${3:-}" ]]; then
        local _keepOut
        for _keepOut in IPv4_out IPv6_out socks5_outbound wireguard_out_IPv6 wireguard_out_IPv4 wireguard_out_IPv4_route wireguard_out_IPv6_route wireguard_outbound; do
            removeXrayOutbound "${_keepOut}"
        done
        addXrayOutbound z_direct_outbound || return 1
        xrayRoutingApply reset false || return 1
    else
        if [[ ! -f "${configPath}09_routing.json" ]]; then
            initXrayRoutingRules "${configPath}09_routing.json" || return 1
        fi
        xrayRoutingApply keep false || return 1
    fi
}

initXrayRoutingRules() {
    cat >"$1" <<'EOF'
{
  "routing": {
    "rules": [
      {
        "type": "field",
        "domain": [
          "domain:gstatic.com",
          "domain:googleapis.com",
	  "domain:googleapis.cn"
        ],
        "outboundTag": "z_direct_outbound"
      }
    ]
  }
}
EOF
}

# 初始化TCP Brutal
initTCPBrutal() {
    echoContent skyBlue "\n进度 $2/${totalProgress} : 初始化TCP_Brutal配置"
    read -r -p "是否使用TCP_Brutal？[y/n]:" tcpBrutalStatus
    if [[ "${tcpBrutalStatus}" == "y" ]]; then
        read -r -p "请输入本地带宽峰值的下行速度（默认：100，单位：Mbps）:" tcpBrutalClientDownloadSpeed
        if [[ -z "${tcpBrutalClientDownloadSpeed}" ]]; then
            tcpBrutalClientDownloadSpeed=100
        fi

        read -r -p "请输入本地带宽峰值的上行速度（默认：50，单位：Mbps）:" tcpBrutalClientUploadSpeed
        if [[ -z "${tcpBrutalClientUploadSpeed}" ]]; then
            tcpBrutalClientUploadSpeed=50
        fi
    fi
}
# 初始化sing-box配置文件
initSingBoxConfig() {
    echoContent skyBlue "\n进度 $2/${totalProgress} : 初始化sing-box配置"

    echo
    local uuid=
    local addClientsStatus=
    local sslDomain=
    if [[ -n "${domain}" ]]; then
        sslDomain="${domain}"
    elif [[ -n "${currentHost}" ]]; then
        sslDomain="${currentHost}"
    fi
    if [[ -n "${currentUUID}" && -z "${lastInstallationConfig}" ]]; then
        read -r -p "读取到上次用户配置，是否使用上次安装的配置 ？[y/n]:" historyUUIDStatus
        if [[ "${historyUUIDStatus}" == "y" ]]; then
            addClientsStatus=true
            echoContent green "\n ---> 使用成功"
        fi
    elif [[ -n "${currentUUID}" && -n "${lastInstallationConfig}" ]]; then
        addClientsStatus=true
    fi

    if [[ -z "${addClientsStatus}" ]]; then
        while :; do
            echoContent yellow "请输入自定义UUID[需合法]，[回车]随机UUID"
            read -r -p 'UUID:' customUUID

            if [[ -n ${customUUID} ]]; then
                if isValidUUID "${customUUID}"; then
                    uuid=${customUUID}
                    break
                else
                    echoContent red " ---> UUID 格式不合法（需标准 8-4-4-4-12 十六进制），请重新输入"
                fi
            else
                uuid=$(/etc/v2ray-agent/sing-box/sing-box generate uuid)
                break
            fi
        done

        echoContent yellow "\n请输入自定义用户名[需合法]，[回车]随机用户名"
        read -r -p '用户名:' customEmail
        if [[ -z ${customEmail} ]]; then
            customEmail="$(echo "${uuid}" | cut -d "-" -f 1)-VLESS_TCP/TLS_Vision"
        fi
    fi

    if [[ -z "${addClientsStatus}" && -z "${uuid}" ]]; then
        addClientsStatus=
        echoContent red "\n ---> uuid读取错误，随机生成"
        uuid=$(/etc/v2ray-agent/sing-box/sing-box generate uuid)
    fi

    if [[ -n "${uuid}" ]]; then
        currentClients='[{"uuid":"'${uuid}'","flow":"xtls-rprx-vision","name":"'${customEmail}'"}]'
        echoContent yellow "\n ${customEmail}:${uuid}"
    fi

    # VLESS Vision
    if echo "${selectCustomInstallType}" | grep -q ",0," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n===================== 配置VLESS+Vision =====================\n"
        echoContent skyBlue "\n开始配置VLESS+Vision协议端口"
        echo
        if [[ "${goldenTrioPreset}" == "true" ]]; then
            result=(8443)
            allowPort 8443
            allowPort 8443 udp
        else
            mapfile -t result < <(initSingBoxPort "${singBoxVLESSVisionPort}")
        fi
        echoContent green "\n ---> VLESS_Vision端口：${result[-1]}"

        checkDNSIP "${domain}"
        removeNginxDefaultConf
        handleSingBox stop

        checkPortOpen "${result[-1]}" "${domain}" || return 1
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/02_VLESS_TCP_inbounds.json
{
    "inbounds":[
        {
          "type": "vless",
          "listen":"::",
          "listen_port":${result[-1]},
          "tag":"VLESSTCP",
          "users":$(initSingBoxClients 0),
          "tls":{
            "server_name": "${sslDomain}",
            "enabled": true,
            "certificate_path": "/etc/v2ray-agent/tls/${sslDomain}.crt",
            "key_path": "/etc/v2ray-agent/tls/${sslDomain}.key"
          }
        }
    ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/02_VLESS_TCP_inbounds.json >/dev/null 2>&1
    fi

    if echo "${selectCustomInstallType}" | grep -q ",1," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n===================== 配置VLESS+WS =====================\n"
        echoContent skyBlue "\n开始配置VLESS+WS协议端口"
        echo
        mapfile -t result < <(initSingBoxPort "${singBoxVLESSWSPort}")
        echoContent green "\n ---> VLESS_WS端口：${result[-1]}"

        checkDNSIP "${domain}"
        removeNginxDefaultConf
        handleSingBox stop
        randomPathFunction
        checkPortOpen "${result[-1]}" "${domain}" || return 1
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/03_VLESS_WS_inbounds.json
{
    "inbounds":[
        {
          "type": "vless",
          "listen":"::",
          "listen_port":${result[-1]},
          "tag":"VLESSWS",
          "users":$(initSingBoxClients 1),
          "tls":{
            "server_name": "${sslDomain}",
            "enabled": true,
            "certificate_path": "/etc/v2ray-agent/tls/${sslDomain}.crt",
            "key_path": "/etc/v2ray-agent/tls/${sslDomain}.key"
          },
          "transport": {
            "type": "ws",
            "path": "/${currentPath}ws",
            "max_early_data": 2048,
            "early_data_header_name": "Sec-WebSocket-Protocol"
          }
        }
    ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/03_VLESS_WS_inbounds.json >/dev/null 2>&1
    fi

    if echo "${selectCustomInstallType}" | grep -q ",3," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n===================== 配置VMess+ws =====================\n"
        echoContent skyBlue "\n开始配置VMess+ws协议端口"
        echo
        mapfile -t result < <(initSingBoxPort "${singBoxVMessWSPort}")
        echoContent green "\n ---> VMess_ws端口：${result[-1]}"

        checkDNSIP "${domain}"
        removeNginxDefaultConf
        handleSingBox stop
        randomPathFunction
        checkPortOpen "${result[-1]}" "${domain}" || return 1
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/05_VMess_WS_inbounds.json
{
    "inbounds":[
        {
          "type": "vmess",
          "listen":"::",
          "listen_port":${result[-1]},
          "tag":"VMessWS",
          "users":$(initSingBoxClients 3),
          "tls":{
            "server_name": "${sslDomain}",
            "enabled": true,
            "certificate_path": "/etc/v2ray-agent/tls/${sslDomain}.crt",
            "key_path": "/etc/v2ray-agent/tls/${sslDomain}.key"
          },
          "transport": {
            "type": "ws",
            "path": "/${currentPath}",
            "max_early_data": 2048,
            "early_data_header_name": "Sec-WebSocket-Protocol"
          }
        }
    ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/05_VMess_WS_inbounds.json >/dev/null 2>&1
    fi

    # VLESS_Reality_Vision
    if echo "${selectCustomInstallType}" | grep -q ",7," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n================= 配置VLESS+Reality+Vision =================\n"
        initRealityClientServersName || return 1
        initRealityKey
        echoContent skyBlue "\n开始配置VLESS+Reality+Vision协议端口"
        echo
        if [[ "${goldenTrioPreset}" == "true" ]]; then
            result=(443)
            allowPort 443
            allowPort 443 udp
        else
            mapfile -t result < <(initSingBoxPort "${singBoxVLESSRealityVisionPort}")
        fi
        echoContent green "\n ---> VLESS_Reality_Vision端口：${result[-1]}"
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/07_VLESS_vision_reality_inbounds.json
{
  "inbounds": [
    {
      "type": "vless",
      "listen":"::",
      "listen_port":${result[-1]},
      "tag": "VLESSReality",
      "users":$(initSingBoxClients 7),
      "tls": {
        "enabled": true,
        "server_name": "${realityServerName}",
        "reality": {
            "enabled": true,
            "handshake":{
                "server": "${realityServerName}",
                "server_port":${realityDomainPort}
            },
            "private_key": "${realityPrivateKey}",
            "short_id": [
                "",
                "6ba85179e30d4fc2"
            ]
        }
      }
    }
  ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/07_VLESS_vision_reality_inbounds.json >/dev/null 2>&1
    fi

    if echo "${selectCustomInstallType}" | grep -q ",8," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n================== 配置VLESS+Reality+gRPC ==================\n"
        initRealityClientServersName || return 1
        initRealityKey
        echoContent skyBlue "\n开始配置VLESS+Reality+gRPC协议端口"
        echo
        mapfile -t result < <(initSingBoxPort "${singBoxVLESSRealityGRPCPort}")
        echoContent green "\n ---> VLESS_Reality_gPRC端口：${result[-1]}"
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/08_VLESS_vision_gRPC_inbounds.json
{
  "inbounds": [
    {
      "type": "vless",
      "listen":"::",
      "listen_port":${result[-1]},
      "users":$(initSingBoxClients 8),
      "tag": "VLESSRealityGRPC",
      "tls": {
        "enabled": true,
        "server_name": "${realityServerName}",
        "reality": {
            "enabled": true,
            "handshake":{
                "server":"${realityServerName}",
                "server_port":${realityDomainPort}
            },
            "private_key": "${realityPrivateKey}",
            "short_id": [
                "",
                "6ba85179e30d4fc2"
            ]
        }
      },
      "transport": {
          "type": "grpc",
          "service_name": "grpc"
      }
    }
  ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/08_VLESS_vision_gRPC_inbounds.json >/dev/null 2>&1
    fi

    if echo "${selectCustomInstallType}" | grep -q ",6," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n================== 配置 Hysteria2 ==================\n"
        echoContent skyBlue "\n开始配置Hysteria2协议端口"
        echo
        if [[ "${goldenTrioPreset}" == "true" ]]; then
            result=(443)
            allowPort 443
            allowPort 443 udp
        else
            mapfile -t result < <(initSingBoxPort "${singBoxHysteria2Port}")
        fi
        echoContent green "\n ---> Hysteria2端口：${result[-1]}"
        initHysteria2Network
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/06_hysteria2_inbounds.json
{
    "inbounds": [
        {
            "type": "hysteria2",
            "tag": "hysteria2",
            "listen": "::",
            "listen_port": ${result[-1]},
            "users": $(initSingBoxClients 6),
            "up_mbps":${hysteria2ClientDownloadSpeed},
            "down_mbps":${hysteria2ClientUploadSpeed},
            "tls": {
                "enabled": true,
                "server_name":"${sslDomain}",
                "alpn": [
                    "h3"
                ],
                "certificate_path": "/etc/v2ray-agent/tls/${sslDomain}.crt",
                "key_path": "/etc/v2ray-agent/tls/${sslDomain}.key"
            }
        }
    ]
}
EOF
        syncSingBoxHysteria2InboundBandwidth "/etc/v2ray-agent/sing-box/conf/config/06_hysteria2_inbounds.json" "${hysteria2ClientDownloadSpeed}" "${hysteria2ClientUploadSpeed}" no_test || return 1
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/06_hysteria2_inbounds.json >/dev/null 2>&1
    fi

    if echo "${selectCustomInstallType}" | grep -q ",4," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n================== 配置 Trojan ==================\n"
        echoContent skyBlue "\n开始配置Trojan协议端口"
        echo
        mapfile -t result < <(initSingBoxPort "${singBoxTrojanPort}")
        echoContent green "\n ---> Trojan端口：${result[-1]}"
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/04_trojan_TCP_inbounds.json
{
    "inbounds": [
        {
            "type": "trojan",
            "listen": "::",
            "listen_port": ${result[-1]},
            "users": $(initSingBoxClients 4),
            "tls": {
                "enabled": true,
                "server_name":"${sslDomain}",
                "certificate_path": "/etc/v2ray-agent/tls/${sslDomain}.crt",
                "key_path": "/etc/v2ray-agent/tls/${sslDomain}.key"
            }
        }
    ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/04_trojan_TCP_inbounds.json >/dev/null 2>&1
    fi

    if echo "${selectCustomInstallType}" | grep -q ",9," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n==================== 配置 Tuic =====================\n"
        echoContent skyBlue "\n开始配置Tuic协议端口"
        echo
        mapfile -t result < <(initSingBoxPort "${singBoxTuicPort}")
        echoContent green "\n ---> Tuic端口：${result[-1]}"
        initTuicProtocol
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/09_tuic_inbounds.json
{
     "inbounds": [
        {
            "type": "tuic",
            "listen": "::",
            "tag": "singbox-tuic-in",
            "listen_port": ${result[-1]},
            "users": $(initSingBoxClients 9),
            "congestion_control": "${tuicAlgorithm}",
            "tls": {
                "enabled": true,
                "server_name":"${sslDomain}",
                "alpn": [
                    "h3"
                ],
                "certificate_path": "/etc/v2ray-agent/tls/${sslDomain}.crt",
                "key_path": "/etc/v2ray-agent/tls/${sslDomain}.key"
            }
        }
    ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/09_tuic_inbounds.json >/dev/null 2>&1
    fi

    if echo "${selectCustomInstallType}" | grep -q ",10," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n==================== 配置 Naive =====================\n"
        echoContent skyBlue "\n开始配置Naive协议端口"
        echo
        mapfile -t result < <(initSingBoxPort "${singBoxNaivePort}")
        echoContent green "\n ---> Naive端口：${result[-1]}"
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/10_naive_inbounds.json
{
     "inbounds": [
        {
            "type": "naive",
            "listen": "::",
            "tag": "singbox-naive-in",
            "listen_port": ${result[-1]},
            "users": $(initSingBoxClients 10),
            "tls": {
                "enabled": true,
                "server_name":"${sslDomain}",
                "certificate_path": "/etc/v2ray-agent/tls/${sslDomain}.crt",
                "key_path": "/etc/v2ray-agent/tls/${sslDomain}.key"
            }
        }
    ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/10_naive_inbounds.json >/dev/null 2>&1
    fi
    if echo "${selectCustomInstallType}" | grep -q ",11," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n===================== 配置VMess+HTTPUpgrade =====================\n"
        echoContent skyBlue "\n开始配置VMess+HTTPUpgrade协议端口"
        echo
        mapfile -t result < <(initSingBoxPort "${singBoxVMessHTTPUpgradePort}")
        echoContent green "\n ---> VMess_HTTPUpgrade端口：${result[-1]}"

        checkDNSIP "${domain}"
        removeNginxDefaultConf
        handleSingBox stop
        randomPathFunction
        rm -rf "${nginxConfigPath}sing_box_VMess_HTTPUpgrade.conf" >/dev/null 2>&1
        checkPortOpen "${result[-1]}" "${domain}" || return 1
        singBoxNginxConfig "$1" "${result[-1]}"
        bootStartup nginx
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/11_VMess_HTTPUpgrade_inbounds.json
{
    "inbounds":[
        {
          "type": "vmess",
          "listen":"127.0.0.1",
          "listen_port":31306,
          "tag":"VMessHTTPUpgrade",
          "users":$(initSingBoxClients 11),
          "transport": {
            "type": "httpupgrade",
            "path": "/${currentPath}"
          }
        }
    ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/11_VMess_HTTPUpgrade_inbounds.json >/dev/null 2>&1
    fi

    if echo "${selectCustomInstallType}" | grep -q ",13," || [[ "$1" == "all" ]]; then
        echoContent yellow "\n================== 配置 AnyTLS ==================\n"
        echoContent skyBlue "\n开始配置AnyTLS协议端口"
        echo
        mapfile -t result < <(initSingBoxPort "${singBoxAnyTLSPort}")
        echoContent green "\n ---> AnyTLS端口：${result[-1]}"
        cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/13_anytls_inbounds.json
{
    "inbounds": [
        {
            "type": "anytls",
            "listen": "::",
            "tag":"anytls",
            "listen_port": ${result[-1]},
            "users": $(initSingBoxClients 13),
            "tls": {
                "enabled": true,
                "server_name":"${sslDomain}",
                "certificate_path": "/etc/v2ray-agent/tls/${sslDomain}.crt",
                "key_path": "/etc/v2ray-agent/tls/${sslDomain}.key"
            }
        }
    ]
}
EOF
    elif [[ -z "$3" ]]; then
        rm /etc/v2ray-agent/sing-box/conf/config/13_anytls_inbounds.json >/dev/null 2>&1
    fi

    if [[ -z "$3" ]]; then
        # A missing or broken merged config can leave readInstallType without a path.
        local singBoxConfigPath="${singBoxConfigPath:-/etc/v2ray-agent/sing-box/conf/config/}"
        # The merge step also reads the shared SOCKS5 routing manifest.
        socks5OutboundPaths
        if [[ -f "$s5State/routes.json" ]]; then
            clearSocks5Routing "$s5State" sing-box || return 1
        fi

        removeSingBoxConfig global_routing || return 1
        removeSingBoxConfig 00_0_ipv6_global_route || return 1
        removeSingBoxConfig 00_0_warp_IPv4_global_route || return 1
        removeSingBoxConfig 00_0_warp_IPv6_global_route || return 1
        removeSingBoxConfig zz_socks5_routes || return 1
        removeSingBoxConfig zz_socks5_outbounds_tail || return 1
        removeSingBoxConfig hysteria2 || return 1

        # Match only the old setStrategyRouting template, including its filename.
        local strategyFile strategyTag
        for strategyFile in "${singBoxConfigPath}"strategy_*.json; do
            [[ -f "$strategyFile" ]] || continue
            strategyTag=${strategyFile##*/}
            if jq -e --arg name "$strategyTag" '
                .route.rules[0] as $r |
                . == {route:{rules:[{inbound:$r.inbound,action:"resolve",strategy:$r.strategy}]}} and
                $name == ("strategy_"+$r.strategy+"_"+$r.inbound+".json")' "$strategyFile" >/dev/null; then
                removeSingBoxConfig "${strategyTag%.json}" || return 1
            fi
        done

        removeSingBoxConfig wireguard_endpoints_IPv4_route || return 1
        removeSingBoxConfig wireguard_endpoints_IPv6_route || return 1
        removeSingBoxConfig wireguard_endpoints_IPv4 || return 1
        removeSingBoxConfig wireguard_endpoints_IPv6 || return 1
        removeSingBoxConfig wireguard_outbound || return 1
        removeSingBoxConfig wireguard_out_IPv4 || return 1
        removeSingBoxConfig wireguard_out_IPv6 || return 1
        removeSingBoxConfig IPv4_route || return 1
        removeSingBoxConfig IPv6_route || return 1
        removeSingBoxConfig IPv4_out || return 1
        removeSingBoxConfig IPv6_out || return 1

        removeSingBoxConfig cn_01_google_play_route || return 1
        removeSingBoxConfig 00_allow_domain_route || return 1
        removeSingBoxConfig cn_block_route || return 1
        removeSingBoxConfig cn_block_ip_route || return 1
        removeSingBoxConfig block_domain_route || return 1
        removeSingBoxConfig block_ip_route || return 1

        # Interrupted addSingBoxRouteRule writes are also included in the merge.
        removeSingBoxConfig 00_allow_domain_route_tmp || return 1
        removeSingBoxConfig cn_block_route_tmp || return 1
        removeSingBoxConfig block_domain_route_tmp || return 1
        removeSingBoxConfig IPv6_route_tmp || return 1
        removeSingBoxConfig wireguard_endpoints_IPv4_route_tmp || return 1
        removeSingBoxConfig wireguard_endpoints_IPv6_route_tmp || return 1

        # Clean fork-specific .domains sidecar files on full reset.
        rm -f "${singBoxConfigPath}"*.domains || return 1

        removeSingBoxConfig cn_block_outbound || return 1
        removeSingBoxConfig block_domain_outbound || return 1
        removeSingBoxConfig block_ip_outbound || return 1
        removeSingBoxConfig block || return 1
        removeSingBoxConfig dns || return 1

        # The standalone SOCKS5 inbound still needs its access rules and direct outbound.
        if [[ ! -f "${singBoxConfigPath}20_socks5_inbounds.json" ]]; then
            removeSingBoxConfig 00_socks5_guard || return 1
            removeSingBoxConfig 00_socks5_dns || return 1
            removeSingBoxConfig 00_socks5_http || return 1
            removeSingBoxConfig 00_socks5_base || return 1
        fi
        if [[ ! -f "${singBoxConfigPath}00_socks5_guard.json" ]]; then
            removeSingBoxConfig 01_direct_outbound || return 1
        elif [[ ! -f "${singBoxConfigPath}01_direct_outbound.json" ]] &&
            jq -es 'all(.[] | .outbounds[]?; .tag != "01_direct_outbound")' "${singBoxConfigPath}"*.json >/dev/null; then
            addSingBoxOutbound 01_direct_outbound || return 1
        fi
    fi

    setSniffRouting
}
# 初始化本地订阅配置，避免重复生成账号节点
initSubscribeLocalConfig() {
    local rootDir=${1:-/etc/v2ray-agent/subscribe_local}
    mkdir -p "${rootDir}/default" "${rootDir}/clashMeta" "${rootDir}/sing-box" || return 1
    rm -rf "${rootDir}/default/"* "${rootDir}/clashMeta/"* "${rootDir}/sing-box/"*
}
urlEncode() { jq -rn --arg s "$1" '$s|@uri'; }

# 通用
defaultBase64Code() {
    local type=$1
    local qrCodeBase64Default
    local port=$2
    local email=$3
    local id=$4
    local add=$5
    local path=$6
    local encodedEmail
    encodedEmail=$(urlEncode "${email}") || return 1
    local outputRoot=${accountSubscriptionLocalRoot:-/etc/v2ray-agent/subscribe_local}
    local user=
    user=$(echo "${email}" | awk -F "[-]" '{print $1}')
    if [[ "${type}" == "vlessXHTTPTLS" ]]; then
        local xhttpTLSURI
        xhttpTLSURI=$(buildVLESSXHTTPTLSURI "${add}" "${port}" "${id}" "${currentHost}" "${path}" "${currentXHTTPMode:-auto}" "${email}") || return 1
        echoContent yellow " ---> 通用格式(VLESS+XHTTP+TLS)"
        echoContent green "    ${xhttpTLSURI}"
        echoContent yellow " ---> 格式化明文(VLESS+XHTTP+TLS)"
        echoContent green "协议类型:VLESS，地址:${add}，伪装域名/SNI:${currentHost}，端口:${port}，用户ID:${id}，安全:tls，传输方式:xhttp，路径:${path}，模式:${currentXHTTPMode:-auto}，账户名:${email}\n"
        printf '%s\n' "${xhttpTLSURI}" >>"${outputRoot}/default/${user}" || return 1
        buildMihomoXHTTPTLSNode "${add}" "${port}" "${id}" "${currentHost}" "${path}" "${currentXHTTPMode:-auto}" "${email}" >>"${outputRoot}/clashMeta/${user}" || return 1
        return 0
    fi
    if [[ ! -f "${outputRoot}/sing-box/${user}" ]]; then
        echo [] >"${outputRoot}/sing-box/${user}" || return 1
    fi
    local singBoxSubscribeLocalConfig=
    if [[ "${type}" == "vlesstcp" ]]; then

        echoContent yellow " ---> 通用格式(VLESS+TCP+TLS_Vision)"
        echoContent green "    vless://${id}@${currentHost}:${port}?encryption=none&security=tls&fp=chrome&type=tcp&host=${currentHost}&headerType=none&sni=${currentHost}&flow=xtls-rprx-vision#${encodedEmail}\n"

        echoContent yellow " ---> 格式化明文(VLESS+TCP+TLS_Vision)"
        echoContent green "协议类型:VLESS，地址:${currentHost}，端口:${port}，用户ID:${id}，安全:tls，client-fingerprint: chrome，传输方式:tcp，flow:xtls-rprx-vision，账户名:${email}\n"
        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
vless://${id}@${currentHost}:${port}?encryption=none&security=tls&type=tcp&host=${currentHost}&fp=chrome&headerType=none&sni=${currentHost}&flow=xtls-rprx-vision#${encodedEmail}
EOF
        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: vless
    server: ${currentHost}
    port: ${port}
    uuid: ${id}
    network: tcp
    tls: true
    udp: true
    flow: xtls-rprx-vision
    client-fingerprint: chrome
EOF
        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg host "${currentHost}" --argjson port "${port}" --arg id "${id}" \
            '. += [{"tag":$email,"type":"vless","server":$host,"server_port":$port,"uuid":$id,"flow":"xtls-rprx-vision","tls":{"enabled":true,"server_name":$host,"utls":{"enabled":true,"fingerprint":"chrome"}},"packet_encoding":"xudp"}]' \
            "${outputRoot}/sing-box/${user}") || return 1
        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1

    elif [[ "${type}" == "vmessws" ]]; then
        qrCodeBase64Default=$(jq -cn --argjson port "${port}" --arg ps "${email}" --arg id "${id}" --arg host "${currentHost}" --arg path "${path}" --arg add "${add}" \
            '{port:$port,ps:$ps,tls:"tls",id:$id,aid:0,v:2,host:$host,type:"none",path:$path,net:"ws",add:$add,method:"none",peer:$host,sni:$host}' | base64 -w 0) || return 1
        qrCodeBase64Default="${qrCodeBase64Default// /}"

        echoContent yellow " ---> 通用json(VMess+WS+TLS)"
        echoContent green "    {\"port\":${port},\"ps\":\"${email}\",\"tls\":\"tls\",\"id\":\"${id}\",\"aid\":0,\"v\":2,\"host\":\"${currentHost}\",\"type\":\"none\",\"path\":\"${path}\",\"net\":\"ws\",\"add\":\"${add}\",\"method\":\"none\",\"peer\":\"${currentHost}\",\"sni\":\"${currentHost}\"}\n"
        echoContent yellow " ---> 通用vmess(VMess+WS+TLS)链接"
        echoContent green "    vmess://${qrCodeBase64Default}\n"
        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
vmess://${qrCodeBase64Default}
EOF
        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: vmess
    server: ${add}
    port: ${port}
    uuid: ${id}
    alterId: 0
    cipher: none
    udp: true
    tls: true
    client-fingerprint: chrome
    servername: ${currentHost}
    network: ws
    ws-opts:
      path: ${path}
      headers:
        Host: ${currentHost}
EOF
        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg add "${add}" --argjson port "${port}" --arg id "${id}" --arg host "${currentHost}" --arg path "${path}" \
            '. += [{"tag":$email,"type":"vmess","server":$add,"server_port":$port,"uuid":$id,"alter_id":0,"tls":{"enabled":true,"server_name":$host,"utls":{"enabled":true,"fingerprint":"chrome"}},"packet_encoding":"packetaddr","transport":{"type":"ws","path":$path,"max_early_data":2048,"early_data_header_name":"Sec-WebSocket-Protocol"}}]' \
            "${outputRoot}/sing-box/${user}") || return 1

        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1


    elif [[ "${type}" == "vlessws" ]]; then

        echoContent yellow " ---> 通用格式(VLESS+WS+TLS)"
        echoContent green "    vless://${id}@${add}:${port}?encryption=none&security=tls&type=ws&host=${currentHost}&sni=${currentHost}&fp=chrome&path=${path}#${encodedEmail}\n"

        echoContent yellow " ---> 格式化明文(VLESS+WS+TLS)"
        echoContent green "    协议类型:VLESS，地址:${add}，伪装域名/SNI:${currentHost}，端口:${port}，client-fingerprint: chrome,用户ID:${id}，安全:tls，传输方式:ws，路径:${path}，账户名:${email}\n"

        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
vless://${id}@${add}:${port}?encryption=none&security=tls&type=ws&host=${currentHost}&sni=${currentHost}&fp=chrome&path=${path}#${encodedEmail}
EOF
        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: vless
    server: ${add}
    port: ${port}
    uuid: ${id}
    udp: true
    tls: true
    network: ws
    client-fingerprint: chrome
    servername: ${currentHost}
    ws-opts:
      path: ${path}
      headers:
        Host: ${currentHost}
EOF

        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg add "${add}" --argjson port "${port}" --arg id "${id}" --arg host "${currentHost}" --arg path "${path}" \
            '. += [{"tag":$email,"type":"vless","server":$add,"server_port":$port,"uuid":$id,"tls":{"enabled":true,"server_name":$host,"utls":{"enabled":true,"fingerprint":"chrome"}},"multiplex":{"enabled":false,"protocol":"smux","max_streams":32},"packet_encoding":"xudp","transport":{"type":"ws","path":$path,"headers":{"Host":$host}}}]' \
            "${outputRoot}/sing-box/${user}") || return 1
        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1

    elif [[ "${type}" == "vlessXHTTP" ]]; then

        local xhttpMldsa65Param=
        if [[ "${coreInstallType}" == "1" && -n "${currentRealityMldsa65Verify}" && "${currentRealityMldsa65Verify}" != "null" ]]; then
            xhttpMldsa65Param="&pqv=${currentRealityMldsa65Verify}"
        fi

        echoContent yellow " ---> 通用格式(VLESS+reality+XHTTP)"
        echoContent green "    vless://${id}@${add}:${port}?encryption=none&security=reality${xhttpMldsa65Param}&type=xhttp&sni=${xrayVLESSRealityXHTTPServerName}&host=${xrayVLESSRealityXHTTPServerName}&fp=chrome&path=${path}&pbk=${currentRealityXHTTPPublicKey}&sid=6ba85179e30d4fc2#${encodedEmail}\n"

        echoContent yellow " ---> 格式化明文(VLESS+reality+XHTTP)"
        echoContent green "协议类型:VLESS reality，地址:${add}，publicKey:${currentRealityXHTTPPublicKey}，shortId: 6ba85179e30d4fc2,serverNames：${xrayVLESSRealityXHTTPServerName}，端口:${port}，路径：${path}，SNI:${xrayVLESSRealityXHTTPServerName}，伪装域名:${xrayVLESSRealityXHTTPServerName}，用户ID:${id}，传输方式:xhttp，账户名:${email}\n"
        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
vless://${id}@${add}:${port}?encryption=none&security=reality${xhttpMldsa65Param}&type=xhttp&sni=${xrayVLESSRealityXHTTPServerName}&fp=chrome&path=${path}&pbk=${currentRealityXHTTPPublicKey}&sid=6ba85179e30d4fc2#${encodedEmail}
EOF

        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: vless
    server: ${add}
    port: ${port}
    uuid: ${id}
    udp: true
    tls: true
    network: xhttp
    client-fingerprint: chrome
    alpn:
      - h2
    servername: ${xrayVLESSRealityXHTTPServerName}
    xhttp-opts:
      path: ${path}
      host: ${xrayVLESSRealityXHTTPServerName}
    reality-opts:
      public-key: ${currentRealityXHTTPPublicKey}
      short-id: 6ba85179e30d4fc2
      support-x25519mlkem768: true
EOF
    elif
        [[ "${type}" == "vlessgrpc" ]]
    then

        echoContent yellow " ---> 通用格式(VLESS+gRPC+TLS)"
        echoContent green "    vless://${id}@${add}:${port}?encryption=none&security=tls&type=grpc&host=${currentHost}&path=${currentPath}grpc&fp=chrome&serviceName=${currentPath}grpc&alpn=h2&sni=${currentHost}#${encodedEmail}\n"

        echoContent yellow " ---> 格式化明文(VLESS+gRPC+TLS)"
        echoContent green "    协议类型:VLESS，地址:${add}，伪装域名/SNI:${currentHost}，端口:${port}，用户ID:${id}，安全:tls，传输方式:gRPC，alpn:h2，client-fingerprint: chrome,serviceName:${currentPath}grpc，账户名:${email}\n"

        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
vless://${id}@${add}:${port}?encryption=none&security=tls&type=grpc&host=${currentHost}&path=${currentPath}grpc&serviceName=${currentPath}grpc&fp=chrome&alpn=h2&sni=${currentHost}#${encodedEmail}
EOF
        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: vless
    server: ${add}
    port: ${port}
    uuid: ${id}
    udp: true
    tls: true
    network: grpc
    client-fingerprint: chrome
    servername: ${currentHost}
    grpc-opts:
      grpc-service-name: ${currentPath}grpc
EOF

        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg add "${add}" --argjson port "${port}" --arg id "${id}" --arg host "${currentHost}" --arg svc "${currentPath}grpc" \
            '. += [{"tag":$email,"type":"vless","server":$add,"server_port":$port,"uuid":$id,"tls":{"enabled":true,"server_name":$host,"utls":{"enabled":true,"fingerprint":"chrome"}},"packet_encoding":"xudp","transport":{"type":"grpc","service_name":$svc}}]' \
            "${outputRoot}/sing-box/${user}") || return 1
        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1

    elif [[ "${type}" == "trojan" ]]; then
        # URLEncode
        echoContent yellow " ---> Trojan(TLS)"
        echoContent green "    trojan://${id}@${currentHost}:${port}?peer=${currentHost}&fp=chrome&sni=${currentHost}&alpn=http/1.1#${currentHost}_Trojan\n"

        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
trojan://${id}@${currentHost}:${port}?peer=${currentHost}&fp=chrome&sni=${currentHost}&alpn=http/1.1#${encodedEmail}_Trojan
EOF

        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: trojan
    server: ${currentHost}
    port: ${port}
    password: ${id}
    client-fingerprint: chrome
    udp: true
    sni: ${currentHost}
EOF
        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg host "${currentHost}" --argjson port "${port}" --arg id "${id}" \
            '. += [{"tag":$email,"type":"trojan","server":$host,"server_port":$port,"password":$id,"tls":{"alpn":["http/1.1"],"enabled":true,"server_name":$host,"utls":{"enabled":true,"fingerprint":"chrome"}}}]' \
            "${outputRoot}/sing-box/${user}") || return 1
        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1

    elif [[ "${type}" == "trojangrpc" ]]; then
        # URLEncode

        echoContent yellow " ---> Trojan gRPC(TLS)"
        echoContent green "    trojan://${id}@${add}:${port}?encryption=none&peer=${currentHost}&fp=chrome&security=tls&type=grpc&sni=${currentHost}&alpn=h2&path=${currentPath}trojangrpc&serviceName=${currentPath}trojangrpc#${encodedEmail}\n"
        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
trojan://${id}@${add}:${port}?encryption=none&peer=${currentHost}&security=tls&type=grpc&fp=chrome&sni=${currentHost}&alpn=h2&path=${currentPath}trojangrpc&serviceName=${currentPath}trojangrpc#${encodedEmail}
EOF
        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    server: ${add}
    port: ${port}
    type: trojan
    password: ${id}
    network: grpc
    sni: ${currentHost}
    udp: true
    grpc-opts:
      grpc-service-name: ${currentPath}trojangrpc
EOF

        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg add "${add}" --argjson port "${port}" --arg id "${id}" --arg host "${currentHost}" --arg svc "${currentPath}trojangrpc" \
            '. += [{"tag":$email,"type":"trojan","server":$add,"server_port":$port,"password":$id,"tls":{"enabled":true,"server_name":$host,"insecure":true,"utls":{"enabled":true,"fingerprint":"chrome"}},"transport":{"type":"grpc","service_name":$svc,"idle_timeout":"15s","ping_timeout":"15s","permit_without_stream":false},"multiplex":{"enabled":false,"protocol":"smux","max_streams":32}}]' \
            "${outputRoot}/sing-box/${user}") || return 1
        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1

    elif [[ "${type}" == "hysteria" ]]; then
        echoContent yellow " ---> Hysteria(TLS)"
        local clashMetaPortContent="port: ${port}"
        local multiPort=
        local multiPortEncode
        local uriPort=${port}
        local speedParams=
        local speedParamsEncode=
        if isHysteria2SpeedSet "${hysteria2ClientUploadSpeed}"; then
            speedParams="${speedParams}upmbps=${hysteria2ClientUploadSpeed}&"
            speedParamsEncode="${speedParamsEncode}upmbps%3D${hysteria2ClientUploadSpeed}%26"
        fi
        if isHysteria2SpeedSet "${hysteria2ClientDownloadSpeed}"; then
            speedParams="${speedParams}downmbps=${hysteria2ClientDownloadSpeed}&"
            speedParamsEncode="${speedParamsEncode}downmbps%3D${hysteria2ClientDownloadSpeed}%26"
        fi
        if echo "${port}" | grep -q "-"; then
            clashMetaPortContent="ports: \"${port}\"
    hop-interval: ${hysteria2HopInterval:-60}"
            multiPort="mport=${port}&"
            multiPortEncode="mport%3D${port}%26"
            uriPort=${hysteriaPort:-${port%%-*}}
        fi

        echoContent green "    hysteria2://${id}@${currentHost}:${uriPort}?${multiPort}${speedParams}peer=${currentHost}&insecure=0&sni=${currentHost}&alpn=h3#${encodedEmail}\n"
        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
hysteria2://${id}@${currentHost}:${uriPort}?${multiPort}${speedParams}peer=${currentHost}&insecure=0&sni=${currentHost}&alpn=h3#${encodedEmail}
EOF
        echoContent yellow " ---> v2rayN(hysteria+TLS)"
        jq -n --arg server "${currentHost}:${uriPort}" --arg password "${id}" --arg host "${currentHost}" \
            --arg port "${port}" --arg interval "${hysteria2HopInterval:-60}s" \
            '{server:$server,socks5:{listen:"127.0.0.1:7798",timeout:300},auth:$password,tls:{sni:$host}} +
            (if $port | contains("-") then {transport:{udp:{hopInterval:$interval}}} else {} end)'

        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: hysteria2
    server: ${currentHost}
    ${clashMetaPortContent}
    password: ${id}
    alpn:
        - h3
    sni: ${currentHost}
EOF
        if isHysteria2SpeedSet "${hysteria2ClientUploadSpeed}"; then
            printf '    up: "%s Mbps"\n' "${hysteria2ClientUploadSpeed}" >>"${outputRoot}/clashMeta/${user}" || return 1
        fi
        if isHysteria2SpeedSet "${hysteria2ClientDownloadSpeed}"; then
            printf '    down: "%s Mbps"\n' "${hysteria2ClientDownloadSpeed}" >>"${outputRoot}/clashMeta/${user}" || return 1
        fi

        local hysteria2Node
        hysteria2Node=$(buildSingBoxHysteria2Node "${port}" "${email}" "${id}") || return 1
        singBoxSubscribeLocalConfig=$(jq --argjson node "${hysteria2Node}" '. += [$node]' "${outputRoot}/sing-box/${user}") || return 1
        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1

    elif [[ "${type}" == "vlessReality" ]]; then
        local realityServerName=${xrayVLESSRealityServerName}
        local publicKey=${currentRealityPublicKey}
        local realityMldsa65Verify=${currentRealityMldsa65Verify}
        local realityMldsa65Param=
        if [[ "${coreInstallType}" == "1" && -n "${realityMldsa65Verify}" && "${realityMldsa65Verify}" != "null" ]]; then
            realityMldsa65Param="&pqv=${realityMldsa65Verify}"
        fi

        if [[ "${coreInstallType}" == "2" ]]; then
            realityServerName=${singBoxVLESSRealityVisionServerName}
            publicKey=${singBoxVLESSRealityPublicKey}
        fi
        echoContent yellow " ---> 通用格式(VLESS+reality+uTLS+Vision)"
        echoContent green "    vless://${id}@$(getPublicIP):${port}?encryption=none&security=reality${realityMldsa65Param}&type=tcp&sni=${realityServerName}&fp=chrome&pbk=${publicKey}&sid=6ba85179e30d4fc2&flow=xtls-rprx-vision#${encodedEmail}\n"

        echoContent yellow " ---> 格式化明文(VLESS+reality+uTLS+Vision)"
        echoContent green "协议类型:VLESS reality，地址:$(getPublicIP)，publicKey:${publicKey}，shortId: 6ba85179e30d4fc2${realityMldsa65Param:+，pqv=${realityMldsa65Verify}}，serverNames：${realityServerName}，端口:${port}，用户ID:${id}，传输方式:tcp，账户名:${email}\n"
        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
vless://${id}@$(getPublicIP):${port}?encryption=none&security=reality${realityMldsa65Param}&type=tcp&sni=${realityServerName}&fp=chrome&pbk=${publicKey}&sid=6ba85179e30d4fc2&flow=xtls-rprx-vision#${encodedEmail}
EOF
        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: vless
    server: $(getPublicIP)
    port: ${port}
    uuid: ${id}
    network: tcp
    tls: true
    udp: true
    flow: xtls-rprx-vision
    packet-encoding: xudp
    servername: ${realityServerName}
    reality-opts:
      public-key: ${publicKey}
      short-id: 6ba85179e30d4fc2
      support-x25519mlkem768: true
    client-fingerprint: chrome
EOF

        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg ip "$(getPublicIP)" --argjson port "${port}" --arg id "${id}" --arg sni "${realityServerName}" --arg pbk "${publicKey}" \
            '. += [{"tag":$email,"type":"vless","server":$ip,"server_port":$port,"uuid":$id,"flow":"xtls-rprx-vision","tls":{"enabled":true,"server_name":$sni,"utls":{"enabled":true,"fingerprint":"chrome"},"reality":{"enabled":true,"public_key":$pbk,"short_id":"6ba85179e30d4fc2"}},"packet_encoding":"xudp"}]' \
            "${outputRoot}/sing-box/${user}") || return 1
        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1

    elif [[ "${type}" == "vlessRealityGRPC" ]]; then
        local realityServerName=${xrayVLESSRealityServerName}
        local publicKey=${currentRealityPublicKey}
        local realityMldsa65Verify=${currentRealityMldsa65Verify}
        local realityMldsa65Param=
        if [[ "${coreInstallType}" == "1" && -n "${realityMldsa65Verify}" && "${realityMldsa65Verify}" != "null" ]]; then
            realityMldsa65Param="&pqv=${realityMldsa65Verify}"
        fi

        if [[ "${coreInstallType}" == "2" ]]; then
            realityServerName=${singBoxVLESSRealityGRPCServerName}
            publicKey=${singBoxVLESSRealityPublicKey}
        fi

        echoContent yellow " ---> 通用格式(VLESS+reality+uTLS+gRPC)"
        echoContent green "    vless://${id}@$(getPublicIP):${port}?encryption=none&security=reality${realityMldsa65Param}&type=grpc&sni=${realityServerName}&fp=chrome&pbk=${publicKey}&sid=6ba85179e30d4fc2&path=grpc&serviceName=grpc#${encodedEmail}\n"

        echoContent yellow " ---> 格式化明文(VLESS+reality+uTLS+gRPC)"
        echoContent green "协议类型:VLESS reality，serviceName:grpc，地址:$(getPublicIP)，publicKey:${publicKey}，shortId: 6ba85179e30d4fc2${realityMldsa65Param:+，pqv=${realityMldsa65Verify}}，serverNames：${realityServerName}，端口:${port}，用户ID:${id}，传输方式:gRPC，client-fingerprint：chrome，账户名:${email}\n"
        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
vless://${id}@$(getPublicIP):${port}?encryption=none&security=reality${realityMldsa65Param}&type=grpc&sni=${realityServerName}&fp=chrome&pbk=${publicKey}&sid=6ba85179e30d4fc2&path=grpc&serviceName=grpc#${encodedEmail}
EOF
        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: vless
    server: $(getPublicIP)
    port: ${port}
    uuid: ${id}
    network: grpc
    tls: true
    udp: true
    servername: ${realityServerName}
    reality-opts:
      public-key: ${publicKey}
      short-id: 6ba85179e30d4fc2
      support-x25519mlkem768: true
    grpc-opts:
      grpc-service-name: "grpc"
    client-fingerprint: chrome
EOF

        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg ip "$(getPublicIP)" --argjson port "${port}" --arg id "${id}" --arg sni "${realityServerName}" --arg pbk "${publicKey}" \
            '. += [{"tag":$email,"type":"vless","server":$ip,"server_port":$port,"uuid":$id,"tls":{"enabled":true,"server_name":$sni,"utls":{"enabled":true,"fingerprint":"chrome"},"reality":{"enabled":true,"public_key":$pbk,"short_id":"6ba85179e30d4fc2"}},"packet_encoding":"xudp","transport":{"type":"grpc","service_name":"grpc"}}]' \
            "${outputRoot}/sing-box/${user}") || return 1
        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1

    elif [[ "${type}" == "tuic" ]]; then
        local tuicUUID=
        tuicUUID=$(echo "${id}" | awk -F "[_]" '{print $1}')

        local tuicPassword=
        tuicPassword=$(echo "${id}" | awk -F "[_]" '{print $2}')

        if [[ -z "${email}" ]]; then
            echoContent red " ---> 读取配置失败，请重新安装"
            return 1
        fi

        echoContent yellow " ---> 格式化明文(Tuic+TLS)"
        echoContent green "    协议类型:Tuic，地址:${currentHost}，端口：${port}，uuid：${tuicUUID}，password：${tuicPassword}，congestion-controller:${tuicAlgorithm}，alpn: h3，账户名:${email}\n"

        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
tuic://${tuicUUID}:${tuicPassword}@${currentHost}:${port}?congestion_control=${tuicAlgorithm}&alpn=h3&sni=${currentHost}&udp_relay_mode=quic&allow_insecure=0#${encodedEmail}
EOF
        echoContent yellow " ---> v2rayN(Tuic+TLS)"
        echo "{\"relay\": {\"server\": \"${currentHost}:${port}\",\"uuid\": \"${tuicUUID}\",\"password\": \"${tuicPassword}\",\"ip\": \"${currentHost}\",\"congestion_control\": \"${tuicAlgorithm}\",\"alpn\": [\"h3\"]},\"local\": {\"server\": \"127.0.0.1:7798\"},\"log_level\": \"warn\"}" | jq

        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    server: ${currentHost}
    type: tuic
    port: ${port}
    uuid: ${tuicUUID}
    password: ${tuicPassword}
    alpn:
     - h3
    congestion-controller: ${tuicAlgorithm}
    reduce-rtt: true
    sni: ${currentHost}
EOF

        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg host "${currentHost}" --argjson port "${port}" --arg uuid "${tuicUUID}" --arg pw "${tuicPassword}" --arg cc "${tuicAlgorithm}" \
            '. += [{"tag":$email,"type":"tuic","server":$host,"server_port":$port,"uuid":$uuid,"password":$pw,"congestion_control":$cc,"tls":{"enabled":true,"server_name":$host,"alpn":["h3"]}}]' \
            "${outputRoot}/sing-box/${user}") || return 1
        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1


    elif [[ "${type}" == "naive" ]]; then
        echoContent yellow " ---> Naive(TLS)"

        echoContent green "    naive+https://${email}:${id}@${currentHost}:${port}?padding=true#${encodedEmail}\n"
        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
naive+https://${email}:${id}@${currentHost}:${port}?padding=true#${encodedEmail}
EOF
    elif [[ "${type}" == "vmessHTTPUpgrade" ]]; then
        qrCodeBase64Default=$(jq -cn --argjson port "${port}" --arg ps "${email}" --arg id "${id}" --arg host "${currentHost}" --arg path "${path}" --arg add "${add}" \
            '{port:$port,ps:$ps,tls:"tls",id:$id,aid:0,v:2,host:$host,type:"none",path:$path,net:"httpupgrade",add:$add,method:"none",peer:$host,sni:$host}' | base64 -w 0) || return 1
        qrCodeBase64Default="${qrCodeBase64Default// /}"

        echoContent yellow " ---> 通用json(VMess+HTTPUpgrade+TLS)"
        echoContent green "    {\"port\":${port},\"ps\":\"${email}\",\"tls\":\"tls\",\"id\":\"${id}\",\"aid\":0,\"v\":2,\"host\":\"${currentHost}\",\"type\":\"none\",\"path\":\"${path}\",\"net\":\"httpupgrade\",\"add\":\"${add}\",\"method\":\"none\",\"peer\":\"${currentHost}\",\"sni\":\"${currentHost}\"}\n"
        echoContent yellow " ---> 通用vmess(VMess+HTTPUpgrade+TLS)链接"
        echoContent green "    vmess://${qrCodeBase64Default}\n"
        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
   vmess://${qrCodeBase64Default}
EOF
        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: vmess
    server: ${add}
    port: ${port}
    uuid: ${id}
    alterId: 0
    cipher: auto
    udp: true
    tls: true
    client-fingerprint: chrome
    servername: ${currentHost}
    network: ws
    ws-opts:
     path: ${path}
     headers:
       Host: ${currentHost}
     v2ray-http-upgrade: true
EOF
        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg add "${add}" --argjson port "${port}" --arg id "${id}" --arg host "${currentHost}" --arg path "${path}" \
            '. += [{"tag":$email,"type":"vmess","server":$add,"server_port":$port,"uuid":$id,"security":"auto","alter_id":0,"tls":{"enabled":true,"server_name":$host,"utls":{"enabled":true,"fingerprint":"chrome"}},"packet_encoding":"packetaddr","transport":{"type":"httpupgrade","path":$path}}]' \
            "${outputRoot}/sing-box/${user}") || return 1

        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1


    elif [[ "${type}" == "anytls" ]]; then
        echoContent yellow " ---> AnyTLS"

        echoContent yellow " ---> 格式化明文(AnyTLS)"
        echoContent green "协议类型:anytls，地址:${currentHost}，端口:${singBoxAnyTLSPort}，用户ID:${id}，传输方式:tcp，账户名:${email}\n"

        echoContent green "    anytls://${id}@${currentHost}:${singBoxAnyTLSPort}?peer=${currentHost}&insecure=0&sni=${currentHost}#${encodedEmail}\n"
        cat <<EOF >>"${outputRoot}/default/${user}" || return 1
anytls://${id}@${currentHost}:${singBoxAnyTLSPort}?peer=${currentHost}&insecure=0&sni=${currentHost}#${encodedEmail}
EOF
        cat <<EOF >>"${outputRoot}/clashMeta/${user}" || return 1
  - name: "${email}"
    type: anytls
    port: ${singBoxAnyTLSPort}
    server: ${currentHost}
    password: ${id}
    client-fingerprint: chrome
    udp: true
    sni: ${currentHost}
    alpn:
      - h2
      - http/1.1
EOF

        singBoxSubscribeLocalConfig=$(jq -r --arg email "${email}" --arg host "${currentHost}" --argjson port "${singBoxAnyTLSPort}" --arg id "${id}" \
            '. += [{"tag":$email,"type":"anytls","server":$host,"server_port":$port,"password":$id,"tls":{"enabled":true,"server_name":$host}}]' \
            "${outputRoot}/sing-box/${user}") || return 1
        echo "${singBoxSubscribeLocalConfig}" | jq . >"${outputRoot}/sing-box/${user}" || return 1
    fi

}

# 获取Reality订阅端口
getRealitySubscriptionPort() {
    local protocol=$1
    if [[ "${coreInstallType}" == "2" ]]; then
        if [[ "${protocol}" == "grpc" ]]; then
            printf '%s\n' "${singBoxVLESSRealityGRPCPort}"
        else
            printf '%s\n' "${singBoxVLESSRealityVisionPort}"
        fi
    else
        printf '%s\n' "${xrayVLESSRealityVisionPort}"
    fi
}

# 从原始账号名得到现有订阅文件使用的用户键。
accountUserKey() {
    local name=$1
    printf '%s\n' "${name%%-*}"
}

accountUserMatches() {
    local user=$1 selectedKey=$2 rawName key
    rawName=$(jq -er '.email // .name // .username // empty | strings' <<<"${user}") || return 1
    key=$(accountUserKey "${rawName}")
    [[ "${key}" == "${selectedKey}" ]]
}

# 读取 Xray 与 sing-box 用户配置，合并成与订阅文件一致的用户列表。
collectAccountUsers() {
    local dir file record name key label
    local seenFiles=$'\n'
    local users='[]'
    for dir in "${configPath}" "${singBoxConfigPath}"; do
        [[ -n "${dir}" && -d "${dir}" ]] || continue
        while IFS= read -r -d '' file; do
            case "${seenFiles}" in *$'\n'"${file}"$'\n'*) continue ;; esac
            seenFiles+="${file}"$'\n'
            jq -e 'type == "object" and (.inbounds | type == "array")' "${file}" >/dev/null 2>&1 || {
                echoContent red " ---> 用户配置无效: ${file}"
                return 1
            }
            label=$(basename "${file}" .json)
            while IFS= read -r record; do
                name=$(jq -er '.email // .name // .username // empty | strings' <<<"${record}") || continue
                key=$(accountUserKey "${name}")
                if [[ -z "${key}" || "${key}" == . || "${key}" == .. || "${key}" == */* || "${key}" == *$'\n'* || "${key}" == *$'\r'* ]]; then
                    echoContent red " ---> 用户名无法安全用于订阅路径: ${name} (${file})"
                    return 1
                fi
                users=$(jq -c --arg key "${key}" --arg name "${name}" --arg protocol "${label}" \
                    '([.[] | select(.key == $key)][0] // {key:$key,names:[],protocols:[]}) as $current |
                     map(select(.key != $key)) + [($current | .names += [$name] | .names |= unique | .protocols += [$protocol] | .protocols |= unique)]' \
                    <<<"${users}") || return 1
            done < <(jq -c '[.inbounds[]? | (.settings.clients[]?, .settings.users[]?, .users[]?)] | .[]' "${file}")
        done < <(find "${dir}" -maxdepth 1 -type f -name '*_inbounds.json' -print0 2>/dev/null)
    done
    jq -c 'sort_by(.key)' <<<"${users}"
}

selectAccountUser() {
    local users=$1 count index selected
    count=$(jq 'length' <<<"${users}") || return 1
    ((count > 0)) || {
        echoContent yellow " ---> 没有可查看的用户"
        return 2
    }
    while :; do
        echoContent skyBlue "\n请选择要查看的用户 (输入 0 或直接回车返回):"
        jq -r 'to_entries[] | "\(.key + 1).\(.value.key)"' <<<"${users}"
        echoContent skyBlue "0.返回账号与订阅管理"
        read -r -p "请输入 [0-${count}]:" selected || return 2
        case "${selected}" in
        0 | '') return 2 ;;
        *[!0-9]*) echoContent red " ---> 选择无效，请重试" ;;
        *)
            index=$((10#${selected}))
            if ((index >= 1 && index <= count)); then
                accountSelectionKey=$(jq -r --argjson index "$((index - 1))" '.[$index].key' <<<"${users}") || return 1
                return 0
            fi
            echoContent red " ---> 选择无效，请重试"
            ;;
        esac
    done
}

# 账号
# Read and validate a complete account configuration before entering user loops.
readAccountUsers() {
    local filter=$1 file=$2
    jq -sc 'if length == 1 and (.[0] | type == "object" and (.inbounds | type == "array"))
        then .[0] | '"${filter}"'
        else error("Invalid account configuration") end' "${file}"
}

showAccounts() {
    local accountViewKey=${2:-}
    local accountSubscriptionLocalRoot=${3:-/etc/v2ray-agent/subscribe_local}
    local user line accountUsers
    readInstallType
    readInstallProtocolType
    readConfigHostPathUUID
    readSingBoxConfig || return 1

    echo
    echoContent skyBlue "\n进度 $1/${totalProgress} : 账号"

    if [[ -z "${accountViewKey}" ]]; then
        initSubscribeLocalConfig "${accountSubscriptionLocalRoot}" || return 1
    else
        mkdir -p "${accountSubscriptionLocalRoot}/default" "${accountSubscriptionLocalRoot}/clashMeta" "${accountSubscriptionLocalRoot}/sing-box" || return 1
    fi
    # VLESS TCP
    if echo ${currentInstallProtocolType} | grep -q ",0,"; then

        echoContent skyBlue "============================= VLESS TCP TLS_Vision [推荐] ==============================\n"
        accountUsers=$(readAccountUsers '(.inbounds[0].settings.clients//.inbounds[0].users)[]' "${configPath}02_VLESS_TCP_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local email=
            email=$(echo "${user}" | jq -r .email//.name)

            echoContent skyBlue "\n ---> 账号:${email}"
            echo
            defaultBase64Code vlesstcp "${currentDefaultPort}${singBoxVLESSVisionPort}" "${email}" "$(echo "${user}" | jq -r .id//.uuid)" || return 1
        done <<<"${accountUsers}"
    fi

    # VLESS WS
    if echo ${currentInstallProtocolType} | grep -q ",1,"; then
        echoContent skyBlue "\n================================ VLESS WS TLS [仅CDN推荐] ================================\n"

        accountUsers=$(readAccountUsers '(.inbounds[0].settings.clients//.inbounds[0].users)[]' "${configPath}03_VLESS_WS_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local email=
            email=$(echo "${user}" | jq -r .email//.name)

            local vlessWSPort=${currentDefaultPort}
            if [[ "${coreInstallType}" == "2" ]]; then
                vlessWSPort="${singBoxVLESSWSPort}"
            fi
            echo
            local vlessWSPath="${currentPath}ws"

            if [[ ${coreInstallType} == "1" ]]; then
                vlessWSPath="/${currentPath}ws"
            elif [[ "${coreInstallType}" == "2" ]]; then
                vlessWSPath="${singBoxVLESSWSPath}"
            fi

            local count=
            while IFS= read -r line; do
                echoContent skyBlue "\n ---> 账号:${email}${count}"
                if [[ -n "${line}" ]]; then
                    defaultBase64Code vlessws "${vlessWSPort}" "${email}${count}" "$(echo "${user}" | jq -r .id//.uuid)" "${line}" "${vlessWSPath}" || return 1
                    count=$((count + 1))
                    echo
                fi
            done < <(echo "${currentCDNAddress}" | tr ',' '\n')
        done <<<"${accountUsers}"
    fi
    # trojan grpc
    if echo ${currentInstallProtocolType} | grep -q ",2,"; then
        echoContent skyBlue "\n================================  Trojan gRPC TLS [仅CDN推荐]  ================================\n"
        accountUsers=$(readAccountUsers '(.inbounds[0].settings.clients)[]' "${configPath}04_trojan_gRPC_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local email=
            email=$(echo "${user}" | jq -r .email)
            local count=
            while IFS= read -r line; do
                echoContent skyBlue "\n ---> 账号:${email}${count}"
                echo
                if [[ -n "${line}" ]]; then
                    defaultBase64Code trojangrpc "${currentDefaultPort}" "${email}${count}" "$(echo "${user}" | jq -r .password)" "${line}" || return 1
                    count=$((count + 1))
                fi
            done < <(echo "${currentCDNAddress}" | tr ',' '\n')

        done <<<"${accountUsers}"
    fi
    # VMess WS
    if echo ${currentInstallProtocolType} | grep -q ",3,"; then
        echoContent skyBlue "\n================================ VMess WS TLS [仅CDN推荐]  ================================\n"
        local vmessWSPath="${currentPath}vws"
        if [[ ${coreInstallType} == "1" ]]; then
            vmessWSPath="/${currentPath}vws"
        elif [[ "${coreInstallType}" == "2" ]]; then
            vmessWSPath="${singBoxVMessWSPath}"
        fi
        accountUsers=$(readAccountUsers '(.inbounds[0].settings.clients//.inbounds[0].users)[]' "${configPath}05_VMess_WS_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local email=
            email=$(echo "${user}" | jq -r .email//.name)

            local vmessPort=${currentDefaultPort}
            if [[ "${coreInstallType}" == "2" ]]; then
                vmessPort="${singBoxVMessWSPort}"
            fi

            local count=
            while IFS= read -r line; do
                echoContent skyBlue "\n ---> 账号:${email}${count}"
                echo
                if [[ -n "${line}" ]]; then
                    defaultBase64Code vmessws "${vmessPort}" "${email}${count}" "$(echo "${user}" | jq -r .id//.uuid)" "${line}" "${vmessWSPath}" || return 1
                    count=$((count + 1))
                fi
            done < <(echo "${currentCDNAddress}" | tr ',' '\n')
        done <<<"${accountUsers}"
    fi

    # trojan tcp
    if echo ${currentInstallProtocolType} | grep -q ",4,"; then
        echoContent skyBlue "\n==================================  Trojan TLS [不推荐] ==================================\n"
        accountUsers=$(readAccountUsers '(.inbounds[0].settings.clients//.inbounds[0].users)[]' "${configPath}04_trojan_TCP_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local email=
            email=$(echo "${user}" | jq -r .email//.name)
            echoContent skyBlue "\n ---> 账号:${email}"

            defaultBase64Code trojan "${currentDefaultPort}${singBoxTrojanPort}" "${email}" "$(echo "${user}" | jq -r .password)" || return 1
        done <<<"${accountUsers}"
    fi
    # VLESS grpc
    if echo ${currentInstallProtocolType} | grep -q ",5,"; then
        echoContent skyBlue "\n=============================== VLESS gRPC TLS [仅CDN推荐]  ===============================\n"
        accountUsers=$(readAccountUsers '(.inbounds[0].settings.clients)[]' "${configPath}06_VLESS_gRPC_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi

            local email=
            email=$(echo "${user}" | jq -r .email)

            local count=
            while IFS= read -r line; do
                echoContent skyBlue "\n ---> 账号:${email}${count}"
                echo
                if [[ -n "${line}" ]]; then
                    defaultBase64Code vlessgrpc "${currentDefaultPort}" "${email}${count}" "$(echo "${user}" | jq -r .id)" "${line}" || return 1
                    count=$((count + 1))
                fi
            done < <(echo "${currentCDNAddress}" | tr ',' '\n')

        done <<<"${accountUsers}"
    fi
    # hysteria2
    if echo ${currentInstallProtocolType} | grep -q ",6," || [[ -n "${hysteriaPort}" ]]; then
        readPortHopping "hysteria2" "${hysteriaPort}"
        echoContent skyBlue "\n================================  Hysteria2 TLS [推荐] ================================\n"
        local hysteriaConfigPath="${configPath}"
        [[ -f "${hysteriaConfigPath}06_hysteria2_inbounds.json" && "${coreInstallType}" == "1" ]] || hysteriaConfigPath="${singBoxConfigPath}"
        local hysteria2DefaultPort=
        if [[ -n "${hysteria2PortHoppingStart}" && -n "${hysteria2PortHoppingEnd}" ]]; then
            hysteria2DefaultPort="${hysteria2PortHopping}"
        else
            hysteria2DefaultPort=${hysteriaPort}
        fi

        local hysteriaUsersFilter='.inbounds[]|.settings.users[]'
        [[ "${hysteriaConfigPath}" != "${singBoxConfigPath}" ]] || hysteriaUsersFilter='.inbounds[]|.users[]'
        accountUsers=$(readAccountUsers "${hysteriaUsersFilter}" "${hysteriaConfigPath}06_hysteria2_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local hysteriaUserName hysteriaUserPassword
            hysteriaUserName=$(echo "${user}" | jq -r '.name // .email')
            hysteriaUserPassword=$(echo "${user}" | jq -r '.password // .auth')
            echoContent skyBlue "\n ---> 账号:${hysteriaUserName}"
            echo
            defaultBase64Code hysteria "${hysteria2DefaultPort}" "${hysteriaUserName}" "${hysteriaUserPassword}" || return 1
        done <<<"${accountUsers}"

    fi

    # VLESS reality vision
    if echo ${currentInstallProtocolType} | grep -q ",7,"; then
        echoContent skyBlue "============================= VLESS reality_vision [推荐]  ==============================\n"
        accountUsers=$(readAccountUsers '(.inbounds[1].settings.clients//.inbounds[0].users)[]' "${configPath}07_VLESS_vision_reality_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local email=
            email=$(echo "${user}" | jq -r .email//.name)

            echoContent skyBlue "\n ---> 账号:${email}"
            echo
            defaultBase64Code vlessReality "$(getRealitySubscriptionPort vision)" "${email}" "$(echo "${user}" | jq -r .id//.uuid)" || return 1
        done <<<"${accountUsers}"
    fi
    # VLESS reality gRPC
    if echo ${currentInstallProtocolType} | grep -q ",8,"; then
        echoContent skyBlue "============================== VLESS reality_gRPC [推荐] ===============================\n"
        accountUsers=$(readAccountUsers '(.inbounds[0].settings.clients//.inbounds[0].users)[]' "${configPath}08_VLESS_vision_gRPC_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local email=
            email=$(echo "${user}" | jq -r .email//.name)

            echoContent skyBlue "\n ---> 账号:${email}"
            echo
            defaultBase64Code vlessRealityGRPC "$(getRealitySubscriptionPort grpc)" "${email}" "$(echo "${user}" | jq -r .id//.uuid)" || return 1
        done <<<"${accountUsers}"
    fi
    # tuic
    if echo ${currentInstallProtocolType} | grep -q ",9," || [[ -n "${tuicPort}" ]]; then
        echoContent skyBlue "\n================================  Tuic TLS [推荐]  ================================\n"
        local tuicConfigPath="${configPath}"
        if [[ "${coreInstallType}" == "1" ]]; then
            tuicConfigPath="${singBoxConfigPath}"
        fi
        accountUsers=$(readAccountUsers '.inbounds[].users[]' "${tuicConfigPath}09_tuic_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            echoContent skyBlue "\n ---> 账号:$(echo "${user}" | jq -r .name)"
            echo
            defaultBase64Code tuic "${singBoxTuicPort}" "$(echo "${user}" | jq -r .name)" "$(echo "${user}" | jq -r .uuid)_$(echo "${user}" | jq -r .password)" || return 1
        done <<<"${accountUsers}"

    fi
    # naive
    if echo ${currentInstallProtocolType} | grep -q ",10," || [[ -n "${singBoxNaivePort}" ]]; then
        echoContent skyBlue "\n================================  naive TLS [推荐，不支持ClashMeta]  ================================\n"

        accountUsers=$(readAccountUsers '.inbounds[]|.users[]' "${configPath}10_naive_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            echoContent skyBlue "\n ---> 账号:$(echo "${user}" | jq -r .username)"
            echo
            defaultBase64Code naive "${singBoxNaivePort}" "$(echo "${user}" | jq -r .username)" "$(echo "${user}" | jq -r .password)" || return 1
        done <<<"${accountUsers}"

    fi
    # VMess HTTPUpgrade
    if echo ${currentInstallProtocolType} | grep -q ",11,"; then
        echoContent skyBlue "\n================================ VMess HTTPUpgrade TLS [仅CDN推荐]  ================================\n"
        local vmessHTTPUpgradePath="${currentPath}vws"
        if [[ ${coreInstallType} == "1" ]]; then
            vmessHTTPUpgradePath="/${currentPath}vws"
        elif [[ "${coreInstallType}" == "2" ]]; then
            vmessHTTPUpgradePath="${singBoxVMessHTTPUpgradePath}"
        fi
        accountUsers=$(readAccountUsers '(.inbounds[0].settings.clients//.inbounds[0].users)[]' "${configPath}11_VMess_HTTPUpgrade_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local email=
            email=$(echo "${user}" | jq -r .email//.name)

            local vmessHTTPUpgradePort=${currentDefaultPort}
            if [[ "${coreInstallType}" == "2" ]]; then
                vmessHTTPUpgradePort="${singBoxVMessHTTPUpgradePort}"
            fi

            local count=
            while IFS= read -r line; do
                echoContent skyBlue "\n ---> 账号:${email}${count}"
                echo
                if [[ -n "${line}" ]]; then
                    defaultBase64Code vmessHTTPUpgrade "${vmessHTTPUpgradePort}" "${email}${count}" "$(echo "${user}" | jq -r .id//.uuid)" "${line}" "${vmessHTTPUpgradePath}" || return 1
                    count=$((count + 1))
                fi
            done < <(echo "${currentCDNAddress}" | tr ',' '\n')
        done <<<"${accountUsers}"
    fi
    # VLESS Reality XHTTP
    if echo ${currentInstallProtocolType} | grep -q ",12,"; then
        echoContent skyBlue "\n================================ VLESS REALITY XHTTP ================================\n"

        accountUsers=$(readAccountUsers '(.inbounds[0].settings.clients//.inbounds[0].users)[]' "${configPath}12_VLESS_XHTTP_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local email=
            email=$(echo "${user}" | jq -r .email//.name)
            echo
            local vlessXHTTPPath="${currentPath}xHTTP"

            local count=
            while IFS= read -r line; do
                echoContent skyBlue "\n ---> 账号:${email}${count}"
                if [[ -z "${line}" ]]; then
                    line=$(getPublicIP)
                fi
                if [[ -n "${line}" ]]; then
                    defaultBase64Code vlessXHTTP "${xrayVLESSRealityXHTTPort}" "${email}${count}" "$(echo "${user}" | jq -r .id//.uuid)" "${line}" "${vlessXHTTPPath}" || return 1
                    count=$((count + 1))
                    echo
                fi
            done < <(echo "${currentCDNAddress}" | tr ',' '\n')
        done <<<"${accountUsers}"
    fi
    # VLESS XHTTP TLS tunnel (Xray-only subscriptions)
    if echo ${currentInstallProtocolType} | grep -q ",14," && [[ -f "${configPath}14_VLESS_XHTTP_TLS_inbounds.json" ]]; then
        echoContent skyBlue "\n================================ VLESS XHTTP TLS [支持CDN] ================================\n"
        local xhttpTLSCDNAddress=
        if [[ -f "/etc/v2ray-agent/cdn" ]]; then
            xhttpTLSCDNAddress=$(head -1 "/etc/v2ray-agent/cdn" | tr -d '\r\n')
        fi
        local xhttpTLSUsedNames=$'\n'
        accountUsers=$(readAccountUsers '.inbounds[0].settings.clients[]?' "${configPath}14_VLESS_XHTTP_TLS_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            local email uuidValue
            email=$(echo "${user}" | jq -r '.email // .name')
            uuidValue=$(echo "${user}" | jq -r '.id // .uuid // .password')
            local endpointIndex=0 nodeName
            while IFS=$'\t' read -r endpointAddress endpointPort endpointMode; do
                [[ -z "${endpointAddress}" ]] && continue
                nodeName=$(buildXHTTPTLSNodeName "${email}" "${endpointIndex}" "${xhttpTLSUsedNames}")
                xhttpTLSUsedNames="${xhttpTLSUsedNames}${nodeName}"$'\n'
                echoContent skyBlue "\n ---> 账号:${nodeName}"
                currentXHTTPMode=${endpointMode}
                defaultBase64Code vlessXHTTPTLS "${endpointPort}" "${nodeName}" "${uuidValue}" "${endpointAddress}" "${currentPath}xHTTP" || return 1
                endpointIndex=$((endpointIndex + 1))
            done < <(listXHTTPTLSEndpoints "$(getPublicIP)" "${xrayVLESSXHTTPTLSPort}" "${xhttpTLSCDNAddress}")
        done <<<"${accountUsers}"
    fi
    # AnyTLS
    if echo ${currentInstallProtocolType} | grep -q ",13,"; then
        echoContent skyBlue "\n================================  AnyTLS ================================\n"

        accountUsers=$(readAccountUsers '.inbounds[]|.users[]' "${configPath}13_anytls_inbounds.json") || return 1
        while IFS= read -r user; do
            [[ -n "${user}" ]] || continue
            if [[ -n "${accountViewKey}" ]] && ! accountUserMatches "${user}" "${accountViewKey}"; then continue; fi
            echoContent skyBlue "\n ---> 账号:$(echo "${user}" | jq -r .name)"
            echo
            defaultBase64Code anytls "${singBoxAnyTLSPort}" "$(echo "${user}" | jq -r .name)" "$(echo "${user}" | jq -r .password)" || return 1
        done <<<"${accountUsers}"

    fi
}
# 移除nginx302配置
removeNginx302() {
    local line
    local count=
    while IFS= read -r line; do

        if ! echo "${line}" | grep -q "request_uri"; then
            local removeIndex=
            removeIndex=$(echo "${line}" | awk -F "[:]" '{print $1}')
            removeIndex=$((removeIndex + count))
            sed -i "${removeIndex}d" "${nginxConfigPath}alone.conf"
            count=$((count - 1))
        fi
    done < <(grep -n "return 302" <"${nginxConfigPath}alone.conf")
}

# 检查302是否成功
checkNginx302() {
    local domain302Status=
    domain302Status=$(curl -s "https://${currentHost}:${currentPort}")
    if echo "${domain302Status}" | grep -q "302"; then
        echoContent green " ---> 302重定向设置完毕"
        return 0
    fi
    echoContent red " ---> 302重定向设置失败，请仔细检查是否和示例相同"
    backupNginxConfig restoreBackup
    return 1
}

# 备份恢复nginx文件
backupNginxConfig() {
    if [[ "$1" == "backup" ]]; then
        cp ${nginxConfigPath}alone.conf /etc/v2ray-agent/alone_backup.conf
        echoContent green " ---> nginx配置文件备份成功"
    fi

    if [[ "$1" == "restoreBackup" ]] && [[ -f "/etc/v2ray-agent/alone_backup.conf" ]]; then
        cp /etc/v2ray-agent/alone_backup.conf ${nginxConfigPath}alone.conf
        echoContent green " ---> nginx配置文件恢复备份成功"
        rm /etc/v2ray-agent/alone_backup.conf
    fi

}
# 添加302配置
addNginx302() {
    local redirectUrl=${1:-}
    if ! [[ "${redirectUrl}" =~ ^https?://[A-Za-z0-9._:/?=\&%-]+$ ]]; then
        echoContent red " ---> 重定向地址格式不合法，仅允许 http(s):// 及安全 URL 字符"
        return 1
    fi
    local line
    local count=1
    while IFS= read -r line; do
        if [[ -n "${line}" ]]; then
            local insertIndex=
            insertIndex="$(echo "${line}" | awk -F "[:]" '{print $1}')"
            insertIndex=$((insertIndex + count))
            sed "${insertIndex}i return 302 '${redirectUrl}';" "${nginxConfigPath}alone.conf" >"${nginxConfigPath}tmpfile" && mv "${nginxConfigPath}tmpfile" "${nginxConfigPath}alone.conf"
            count=$((count + 1))
        else
            echoContent red " ---> 302添加失败"
            backupNginxConfig restoreBackup
            return 1
        fi

    done < <(grep -n "location / {" <"${nginxConfigPath}alone.conf")
}

# 更新伪装站
updateNginxBlog() {
    if [[ "${coreInstallType}" == "2" ]]; then
        echoContent red "\n ---> 此功能仅支持Xray-core内核"
        read -r -p "按回车键返回站点与证书管理..." _
        siteCertMenu
        return 0
    fi

    echoContent skyBlue "\n进度 $1/${totalProgress} : 更换伪装站点"

    if ! echo "${currentInstallProtocolType}" | grep -q ",0," || [[ -z "${coreInstallType}" ]]; then
        echoContent red "\n ---> 由于环境依赖，请先安装Xray-core的VLESS_TCP_TLS_Vision"
        read -r -p "按回车键返回站点与证书管理..." _
        siteCertMenu
        return 0
    fi
    echoContent red "=============================================================="
    echoContent yellow "# 如需自定义，请手动复制模版文件到 ${nginxStaticPath} \n"
    echoContent yellow "1.新手引导"
    echoContent yellow "2.游戏网站"
    echoContent yellow "3.个人博客01"
    echoContent yellow "4.企业站"
    echoContent yellow "5.解锁加密的音乐文件模版[https://github.com/ix64/unlock-music]"
    echoContent yellow "6.mikutap[https://github.com/HFIProgramming/mikutap]"
    echoContent yellow "7.企业站02"
    echoContent yellow "8.个人博客02"
    echoContent yellow "9.404自动跳转baidu"
    echoContent yellow "10.302重定向网站"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent skyBlue "0. 返回站点与证书管理"
    echoContent red "=============================================================="
    read -r -p "请选择 [0-10]: " selectInstallNginxBlogType

    if [[ "${selectInstallNginxBlogType}" == "0" || -z "${selectInstallNginxBlogType}" ]]; then
        siteCertMenu
        return 0
    fi

    if [[ "${selectInstallNginxBlogType}" == "10" ]]; then
        if [[ "${coreInstallType}" == "2" ]]; then
            echoContent red "\n ---> 此功能仅支持Xray-core内核，请等待后续更新"
            updateNginxBlog 1
            return 0
        fi
        while :; do
            echoContent red "\n=============================================================="
            echoContent yellow "重定向的优先级更高，配置302之后如果更改伪装站点，根路由下伪装站点将不起作用"
            echoContent yellow "如想要伪装站点实现作用需删除302重定向配置\n"
            echoContent yellow "1.添加"
            echoContent yellow "2.删除"
            echoContent skyBlue "--------------------------------------------------------------"
            echoContent skyBlue "0.返回伪装站点菜单"
            echoContent red "=============================================================="
            read -r -p "请选择 [0-2]: " redirectStatus

            if [[ "${redirectStatus}" == "0" || -z "${redirectStatus}" ]]; then
                updateNginxBlog 1
                return 0
            elif [[ "${redirectStatus}" == "1" ]]; then
                backupNginxConfig backup
                read -r -p "请输入要重定向的域名,例如 https://www.baidu.com (留空取消):" redirectDomain
                if [[ -z "${redirectDomain}" ]]; then
                    continue
                fi
                if ! [[ "${redirectDomain}" =~ ^https?://[A-Za-z0-9._:/?=\&%-]+$ ]]; then
                    echoContent red " ---> 重定向 URL 不合法，需以 http:// 或 https:// 开头且不含引号/分号/空白等特殊字符"
                    continue
                fi
                removeNginx302
                addNginx302 "${redirectDomain}" || continue
                handleNginx stop
                handleNginx start
                if ! isNginxRunning; then
                    backupNginxConfig restoreBackup
                    handleNginx start
                    updateNginxBlog 1
                    return 0
                fi
                checkNginx302
                updateNginxBlog 1
                return 0
            elif [[ "${redirectStatus}" == "2" ]]; then
                removeNginx302
                echoContent green " ---> 移除302重定向成功"
                updateNginxBlog 1
                return 0
            else
                echoContent red " ---> 输入无效，请输入 0-2"
            fi
        done
    fi
    if [[ "${selectInstallNginxBlogType}" =~ ^[1-9]$ ]]; then
        if [[ -n "${nginxStaticPath}" && "${nginxStaticPath}" != "/" && -d "${nginxStaticPath}" ]]; then
            rm -rf "${nginxStaticPath}"*
        fi

        if [[ "${release}" == "alpine" ]]; then
            wget -q -P "${nginxStaticPath}" "https://raw.githubusercontent.com/BG666888/v2ray-agent/master/fodder/blog/unable/html${selectInstallNginxBlogType}.zip"
        else
            wget -q "${wgetShowProgressStatus}" -P "${nginxStaticPath}" "https://raw.githubusercontent.com/BG666888/v2ray-agent/master/fodder/blog/unable/html${selectInstallNginxBlogType}.zip"
        fi

        unzip -o "${nginxStaticPath}html${selectInstallNginxBlogType}.zip" -d "${nginxStaticPath}" >/dev/null
        rm -f "${nginxStaticPath}html${selectInstallNginxBlogType}.zip"*
        echoContent green " ---> 更换伪站成功"
        read -r -p "按回车键返回伪装站点菜单..." _
        updateNginxBlog 1
    else
        echoContent red " ---> 选择错误，请重新选择"
        updateNginxBlog 1
    fi
}

# 收集已安装协议与端口清单（填充 collectedProtoNames/Files/Ports/Types/Cores/Hops）
collectInstalledPorts() {
    collectedProtoNames=()
    collectedProtoFiles=()
    collectedProtoPorts=()
    collectedProtoTypes=()
    collectedProtoCores=()
    collectedProtoHops=()

    local pFile="" pPort="" pCore="" hopInfo=""

    # 1. VLESS TCP (TLS / Vision)
    if echo "${currentInstallProtocolType}" | grep -q ",0,"; then
        if [[ "${coreInstallType}" == "1" && -f "${configPath}02_VLESS_TCP_inbounds.json" ]]; then
            pFile="${configPath}02_VLESS_TCP_inbounds.json"
            pPort=$(jq -r '.inbounds[0].port // empty' "${pFile}" 2>/dev/null)
            if [[ -n "${pPort}" ]]; then
                collectedProtoNames+=("VLESS TCP (TLS_Vision)")
                collectedProtoFiles+=("${pFile}")
                collectedProtoPorts+=("${pPort}")
                collectedProtoTypes+=("tcp")
                collectedProtoCores+=("xray")
                collectedProtoHops+=("")
            fi
        fi
        if [[ -n "${singBoxConfigPath}" && -f "${singBoxConfigPath}02_VLESS_TCP_inbounds.json" ]]; then
            pFile="${singBoxConfigPath}02_VLESS_TCP_inbounds.json"
            pPort=$(jq -r '.inbounds[0].listen_port // empty' "${pFile}" 2>/dev/null)
            if [[ -n "${pPort}" ]]; then
                collectedProtoNames+=("VLESS TCP (TLS_Vision) [sing-box]")
                collectedProtoFiles+=("${pFile}")
                collectedProtoPorts+=("${pPort}")
                collectedProtoTypes+=("tcp")
                collectedProtoCores+=("sing-box")
                collectedProtoHops+=("")
            fi
        fi
    fi

    # 2. Hysteria2
    if echo "${currentInstallProtocolType}" | grep -q ",6," || [[ -n "${hysteriaPort}" ]]; then
        if [[ "${coreInstallType}" == "1" && -f "${configPath}06_hysteria2_inbounds.json" ]]; then
            pFile="${configPath}06_hysteria2_inbounds.json"
            pPort=$(jq -r '.inbounds[0].port // empty' "${pFile}" 2>/dev/null)
            if [[ -n "${pPort}" ]]; then
                hopInfo=""
                readPortHopping "hysteria2" "${pPort}" >/dev/null 2>&1
                [[ -n "${hysteria2PortHoppingStart}" ]] && hopInfo=" (跳跃: ${hysteria2PortHopping})"
                collectedProtoNames+=("Hysteria2 TLS")
                collectedProtoFiles+=("${pFile}")
                collectedProtoPorts+=("${pPort}")
                collectedProtoTypes+=("udp")
                collectedProtoCores+=("xray")
                collectedProtoHops+=("${hopInfo}")
            fi
        fi
        if [[ -n "${singBoxConfigPath}" && -f "${singBoxConfigPath}06_hysteria2_inbounds.json" ]]; then
            pFile="${singBoxConfigPath}06_hysteria2_inbounds.json"
            pPort=$(jq -r '.inbounds[0].listen_port // empty' "${pFile}" 2>/dev/null)
            if [[ -n "${pPort}" ]]; then
                hopInfo=""
                readPortHopping "hysteria2" "${pPort}" >/dev/null 2>&1
                [[ -n "${hysteria2PortHoppingStart}" ]] && hopInfo=" (跳跃: ${hysteria2PortHopping})"
                collectedProtoNames+=("Hysteria2 TLS [sing-box]")
                collectedProtoFiles+=("${pFile}")
                collectedProtoPorts+=("${pPort}")
                collectedProtoTypes+=("udp")
                collectedProtoCores+=("sing-box")
                collectedProtoHops+=("${hopInfo}")
            fi
        fi
    fi

    # 3. VLESS Reality (Vision)
    if echo "${currentInstallProtocolType}" | grep -q ",7,"; then
        if [[ "${coreInstallType}" == "1" && -f "${configPath}07_VLESS_vision_reality_inbounds.json" ]]; then
            pFile="${configPath}07_VLESS_vision_reality_inbounds.json"
            pPort=$(jq -r '.inbounds[0].port // empty' "${pFile}" 2>/dev/null)
            if [[ -n "${pPort}" ]]; then
                collectedProtoNames+=("VLESS Reality (Vision)")
                collectedProtoFiles+=("${pFile}")
                collectedProtoPorts+=("${pPort}")
                collectedProtoTypes+=("tcp")
                collectedProtoCores+=("xray")
                collectedProtoHops+=("")
            fi
        fi
        if [[ -n "${singBoxConfigPath}" && -f "${singBoxConfigPath}07_VLESS_vision_reality_inbounds.json" ]]; then
            pFile="${singBoxConfigPath}07_VLESS_vision_reality_inbounds.json"
            pPort=$(jq -r '.inbounds[0].listen_port // empty' "${pFile}" 2>/dev/null)
            if [[ -n "${pPort}" ]]; then
                collectedProtoNames+=("VLESS Reality (Vision) [sing-box]")
                collectedProtoFiles+=("${pFile}")
                collectedProtoPorts+=("${pPort}")
                collectedProtoTypes+=("tcp")
                collectedProtoCores+=("sing-box")
                collectedProtoHops+=("")
            fi
        fi
    fi

    # 4. VLESS Reality (gRPC)
    if echo "${currentInstallProtocolType}" | grep -q ",8,"; then
        if [[ "${coreInstallType}" == "1" && -f "${configPath}08_VLESS_vision_gRPC_inbounds.json" ]]; then
            pFile="${configPath}08_VLESS_vision_gRPC_inbounds.json"
            pPort=$(jq -r '.inbounds[0].port // empty' "${pFile}" 2>/dev/null)
            if [[ -n "${pPort}" ]]; then
                collectedProtoNames+=("VLESS Reality (gRPC)")
                collectedProtoFiles+=("${pFile}")
                collectedProtoPorts+=("${pPort}")
                collectedProtoTypes+=("tcp")
                collectedProtoCores+=("xray")
                collectedProtoHops+=("")
            fi
        fi
        if [[ -n "${singBoxConfigPath}" && -f "${singBoxConfigPath}08_VLESS_vision_gRPC_inbounds.json" ]]; then
            pFile="${singBoxConfigPath}08_VLESS_vision_gRPC_inbounds.json"
            pPort=$(jq -r '.inbounds[0].listen_port // empty' "${pFile}" 2>/dev/null)
            if [[ -n "${pPort}" ]]; then
                collectedProtoNames+=("VLESS Reality (gRPC) [sing-box]")
                collectedProtoFiles+=("${pFile}")
                collectedProtoPorts+=("${pPort}")
                collectedProtoTypes+=("tcp")
                collectedProtoCores+=("sing-box")
                collectedProtoHops+=("")
            fi
        fi
    fi

    # 4b. VLESS Reality (XHTTP)
    if echo "${currentInstallProtocolType}" | grep -q ",12,"; then
        pFile="" pPort="" pCore=""
        if [[ "${coreInstallType}" == "1" && -f "${configPath}12_VLESS_XHTTP_inbounds.json" ]]; then
            pFile="${configPath}12_VLESS_XHTTP_inbounds.json"
            pPort=$(jq -r '.inbounds[0].port // empty' "${pFile}" 2>/dev/null)
            pCore="xray"
        fi
        if [[ -n "${pPort}" ]]; then
            collectedProtoNames+=("VLESS Reality (XHTTP)")
            collectedProtoFiles+=("${pFile}")
            collectedProtoPorts+=("${pPort}")
            collectedProtoTypes+=("tcp")
            collectedProtoCores+=("${pCore}")
            collectedProtoHops+=("")
        fi
    fi

    # 4c. VLESS XHTTP (TLS)
    if echo "${currentInstallProtocolType}" | grep -q ",14,"; then
        pFile="" pPort="" pCore=""
        if [[ "${coreInstallType}" == "1" && -f "${configPath}14_VLESS_XHTTP_TLS_inbounds.json" ]]; then
            pFile="${configPath}14_VLESS_XHTTP_TLS_inbounds.json"
            pPort=$(jq -r '.inbounds[1].port // empty' "${pFile}" 2>/dev/null)
            pCore="xray"
        fi
        if [[ -n "${pPort}" ]]; then
            collectedProtoNames+=("VLESS XHTTP (TLS)")
            collectedProtoFiles+=("${pFile}")
            collectedProtoPorts+=("${pPort}")
            collectedProtoTypes+=("tcp")
            collectedProtoCores+=("${pCore}")
            collectedProtoHops+=("")
        fi
    fi

    # 4d. Trojan TCP (TLS) — Xray 下 Trojan 为 Nginx 内部回落 (127.0.0.1:31296)，仅采集 sing-box 独立入站
    if echo "${currentInstallProtocolType}" | grep -q ",4,"; then
        pFile="" pPort="" pCore=""
        if [[ -n "${singBoxConfigPath}" && -f "${singBoxConfigPath}04_trojan_TCP_inbounds.json" ]]; then
            pFile="${singBoxConfigPath}04_trojan_TCP_inbounds.json"
            pPort=$(jq -r '.inbounds[0].listen_port // empty' "${pFile}" 2>/dev/null)
            pCore="sing-box"
        fi
        if [[ -n "${pPort}" ]]; then
            collectedProtoNames+=("Trojan TCP (TLS) [sing-box]")
            collectedProtoFiles+=("${pFile}")
            collectedProtoPorts+=("${pPort}")
            collectedProtoTypes+=("tcp")
            collectedProtoCores+=("${pCore}")
            collectedProtoHops+=("")
        fi
    fi

    # 5. TUIC
    if echo "${currentInstallProtocolType}" | grep -q ",9," || [[ -n "${tuicPort}" ]]; then
        pFile="" pPort="" pCore="" hopInfo=""
        if [[ -n "${singBoxConfigPath}" && -f "${singBoxConfigPath}09_tuic_inbounds.json" ]]; then
            pFile="${singBoxConfigPath}09_tuic_inbounds.json"
            pPort=$(jq -r '.inbounds[0].listen_port // empty' "${pFile}" 2>/dev/null)
            pCore="sing-box"
        fi
        if [[ -n "${pPort}" ]]; then
            readPortHopping "tuic" "${pPort}" >/dev/null 2>&1
            if [[ -n "${tuicPortHoppingStart}" ]]; then
                hopInfo=" (跳跃: ${tuicPortHopping})"
            fi
            collectedProtoNames+=("TUIC TLS")
            collectedProtoFiles+=("${pFile}")
            collectedProtoPorts+=("${pPort}")
            collectedProtoTypes+=("udp")
            collectedProtoCores+=("${pCore}")
            collectedProtoHops+=("${hopInfo}")
        fi
    fi

    # 6. Nginx 订阅端口
    if [[ -n "${subscribePort}" && -f "${nginxConfigPath}subscribe.conf" ]]; then
        collectedProtoNames+=("Nginx 订阅服务")
        collectedProtoFiles+=("${nginxConfigPath}subscribe.conf")
        collectedProtoPorts+=("${subscribePort}")
        collectedProtoTypes+=("tcp")
        collectedProtoCores+=("nginx")
        collectedProtoHops+=("")
    fi
}

# 检查指定协议/端口是否正在本机监听
checkPortListening() {
    local proto="$1"
    local port="$2"
    [[ -z "${port}" ]] && return 1
    if command -v ss >/dev/null 2>&1; then
        if [[ "${proto}" == "udp" ]]; then
            ss -lnu 2>/dev/null | awk 'NR>1 {print $(NF-1)}' | grep -Eq "(:|\\*)${port}$" && return 0
        else
            ss -lnt 2>/dev/null | awk 'NR>1 {print $(NF-1)}' | grep -Eq "(:|\\*)${port}$" && return 0
        fi
    elif command -v lsof >/dev/null 2>&1; then
        if [[ "${proto}" == "udp" ]]; then
            lsof -iUDP:"${port}" -P -n 2>/dev/null | grep -q . && return 0
        else
            lsof -iTCP:"${port}" -sTCP:LISTEN -P -n 2>/dev/null | grep -q . && return 0
        fi
    fi
    return 1
}

# 读取进程 RSS 内存占用（MB，兼容 BusyBox 与 Procps）
getProcessRssMb() {
    local pid="$1"
    local memKb=""
    if [[ -r "/proc/${pid}/status" ]]; then
        memKb=$(awk '/^VmRSS:/ {print $2; exit}' "/proc/${pid}/status" 2>/dev/null)
    fi
    if [[ ! "${memKb}" =~ ^[0-9]+$ ]]; then
        memKb=$(ps -o rss= -p "${pid}" 2>/dev/null | tr -d ' ')
    fi
    awk -v k="${memKb:-0}" 'BEGIN {printf "%.1f", k/1024}'
}

# Reality 伪装域名实时握手探活 (TLSv1.3 + ALPN h2 + 非CF检查)
checkRealitySniHealth() {
    local sni="$1"
    [[ -z "${sni}" ]] && return 0

    local startMs endMs costText=""
    startMs=$(date +%s%3N 2>/dev/null)
    [[ ! "${startMs}" =~ ^[0-9]+$ ]] && startMs=""

    local tlsOut=""
    if command -v timeout >/dev/null 2>&1; then
        if timeout 1 true >/dev/null 2>&1; then
            tlsOut=$(timeout 5 openssl s_client -connect "${sni}:443" -servername "${sni}" -alpn h2 -tls1_3 </dev/null 2>/dev/null)
        elif timeout -t 1 true >/dev/null 2>&1; then
            tlsOut=$(timeout -t 5 openssl s_client -connect "${sni}:443" -servername "${sni}" -alpn h2 -tls1_3 </dev/null 2>/dev/null)
        else
            tlsOut=$(openssl s_client -connect "${sni}:443" -servername "${sni}" -alpn h2 -tls1_3 </dev/null 2>/dev/null)
        fi
    else
        tlsOut=$(openssl s_client -connect "${sni}:443" -servername "${sni}" -alpn h2 -tls1_3 </dev/null 2>/dev/null)
    fi

    if [[ -n "${startMs}" ]]; then
        endMs=$(date +%s%3N 2>/dev/null)
        if [[ "${endMs}" =~ ^[0-9]+$ ]]; then
            costText=" | 耗时 $((endMs - startMs))ms"
        fi
    fi

    local hasTls13=false hasAlpnH2=false hasCertOk=false
    echo "${tlsOut}" | grep -Eq "Protocol[[:space:]]*:[[:space:]]*TLSv1\.3|New, TLSv1\.3" && hasTls13=true
    echo "${tlsOut}" | grep -Eq "ALPN protocol:[[:space:]]*h2" && hasAlpnH2=true
    echo "${tlsOut}" | grep -Eq "Verify return code:[[:space:]]*0" && hasCertOk=true

    local cfWarn=""
    if command -v curl >/dev/null 2>&1; then
        local hdrs
        hdrs=$(curl -sI --max-time 3 "https://${sni}" 2>/dev/null | tr -d '\r')
        if echo "${hdrs}" | grep -qiE "^server:[[:space:]]*cloudflare|^cf-ray:"; then
            cfWarn=" (提示: 检测到 Cloudflare CDN 特征，建议更换直连大厂源站)"
        fi
    fi

    if [[ "${hasTls13}" == "true" && "${hasAlpnH2}" == "true" && "${hasCertOk}" == "true" ]]; then
        echoContent green "    ${sni}:443  ->  [TLSv1.3 + H2 + 证书信任 正常${costText}]${cfWarn}"
    elif [[ -n "${tlsOut}" ]]; then
        echoContent yellow "    ${sni}:443  ->  [握手异常: TLS1.3=${hasTls13}, H2=${hasAlpnH2}, 证书OK=${hasCertOk}${costText}]${cfWarn}"
    else
        echoContent red "    ${sni}:443  ->  [无法握手或连接超时，请更换伪装域名]"
    fi
}

# 向待检测端口列表追加未在 portManagement 中列出的协议端口
appendExtraHealthPort() {
    local pName="$1"
    local pPort="$2"
    local pType="${3:-tcp}"
    if [[ "${pPort}" =~ ^[0-9]+$ ]]; then
        collectedProtoNames+=("${pName}")
        collectedProtoFiles+=("")
        collectedProtoPorts+=("${pPort}")
        collectedProtoTypes+=("${pType}")
        collectedProtoCores+=("sing-box")
        collectedProtoHops+=("")
    fi
}

# 节点健康自检面板
nodeHealthCheck() {
    readInstallType
    readInstallProtocolType
    readConfigHostPathUUID
    readSingBoxConfig >/dev/null 2>&1
    readNginxSubscribe >/dev/null 2>&1

    echoContent skyBlue "\n========================= 节点健康自检面板 ========================="

    # 1. 核心进程与内存占用
    echoContent yellow "  [1/5] 核心进程与服务状态"
    local pid memMb
    pid=$(pgrep -f "xray/xray" 2>/dev/null | head -n 1)
    if [[ -n "${pid}" ]]; then
        memMb=$(getProcessRssMb "${pid}")
        echoContent green "    Xray-core  : 运行中 (PID: ${pid} | 内存: ${memMb} MB)"
    elif [[ "${coreInstallType}" == "1" ]]; then
        echoContent red "    Xray-core  : 未运行！(请检查日志或重启核心)"
    else
        echoContent white "    Xray-core  : 未安装"
    fi

    pid=$(pgrep -f "sing-box/sing-box" 2>/dev/null | head -n 1)
    if [[ -n "${pid}" ]]; then
        memMb=$(getProcessRssMb "${pid}")
        echoContent green "    sing-box   : 运行中 (PID: ${pid} | 内存: ${memMb} MB)"
    elif [[ "${coreInstallType}" == "2" ]] || { [[ -n "${singBoxConfigPath}" ]] && { [[ -f "${singBoxConfigPath}06_hysteria2_inbounds.json" ]] || [[ -f "${singBoxConfigPath}09_tuic_inbounds.json" ]] || [[ -f "${singBoxConfigPath}20_socks5_inbounds.json" ]]; }; }; then
        echoContent red "    sing-box   : 未运行！(请检查日志或重启核心)"
    else
        echoContent white "    sing-box   : 未安装"
    fi

    pid=$(pgrep -x "nginx" 2>/dev/null | head -n 1)
    if [[ -z "${pid}" ]]; then
        pid=$(pgrep -f "/nginx" 2>/dev/null | head -n 1)
    fi
    if [[ -n "${pid}" ]]; then
        echoContent green "    Nginx      : 运行中 (PID: ${pid})"
    elif command -v nginx >/dev/null 2>&1 || [[ -x /usr/sbin/nginx || -x /usr/local/nginx/sbin/nginx ]]; then
        echoContent yellow "    Nginx      : 已安装但未运行"
    else
        echoContent white "    Nginx      : 未安装(纯 Reality/QUIC 免依赖模式)"
    fi

    # 2. 内核 BBR 与网络连通性
    echoContent yellow "\n  [2/5] 内核 BBR 拥塞控制与网络出站"
    local cc qdisc
    cc=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)
    qdisc=$(sysctl -n net.core.default_qdisc 2>/dev/null)
    if [[ "${cc}" == "bbr" ]]; then
        echoContent green "    BBR 状态   : 已开启 (${cc} + ${qdisc:-unknown})"
    else
        echoContent yellow "    BBR 状态   : 未开启 (${cc:-unknown} + ${qdisc:-unknown})，建议在菜单「BBR 与调优」启用"
    fi

    if command -v curl >/dev/null 2>&1; then
        local v4Code v6Code
        v4Code=$(curl -4 -fsSo /dev/null --max-time 3 -w "%{http_code}" https://cp.cloudflare.com/generate_204 2>/dev/null)
        v6Code=$(curl -6 -fsSo /dev/null --max-time 3 -w "%{http_code}" https://cp.cloudflare.com/generate_204 2>/dev/null)
        if [[ "${v4Code}" == "204" ]]; then
            echoContent green "    IPv4 出站  : 连通正常"
        else
            echoContent red "    IPv4 出站  : 连接超时或受限 (状态码: ${v4Code:-N/A})"
        fi
        if [[ "${v6Code}" == "204" ]]; then
            echoContent green "    IPv6 出站  : 连通正常"
        else
            echoContent white "    IPv6 出站  : 未配置或不可达"
        fi
    fi

    # 3. 协议端口实际监听核验
    echoContent yellow "\n  [3/5] 协议端口监听核验 (ss/lsof 实测)"
    collectInstalledPorts

    if [[ "${coreInstallType}" == "2" ]]; then
        appendExtraHealthPort "VLESS+WS" "${singBoxVLESSWSPort}" "tcp"
        appendExtraHealthPort "VMess+WS" "${singBoxVMessWSPort}" "tcp"
        appendExtraHealthPort "VMess+HTTPUpgrade" "${singBoxVMessHTTPUpgradePort}" "tcp"
    fi
    appendExtraHealthPort "AnyTLS" "${singBoxAnyTLSPort}" "tcp"
    appendExtraHealthPort "Naive" "${singBoxNaivePort}" "tcp"
    appendExtraHealthPort "SOCKS5" "${singBoxSocks5Port}" "tcp"

    local -a tcpPortsList=() udpPortsList=() hopRangeList=()
    local i pName pPort pType pHop
    if [[ ${#collectedProtoPorts[@]} -eq 0 ]]; then
        echoContent white "    暂未检测到已安装的协议端口"
    else
        for ((i = 0; i < ${#collectedProtoPorts[@]}; i++)); do
            pName="${collectedProtoNames[i]}"
            pPort="${collectedProtoPorts[i]}"
            pType="${collectedProtoTypes[i]}"
            pHop="${collectedProtoHops[i]}"
            if [[ "${pType}" == "udp" ]]; then
                udpPortsList+=("${pPort}")
            else
                tcpPortsList+=("${pPort}")
            fi
            if [[ -n "${pHop}" ]]; then
                hopRangeList+=("${pHop}")
            fi
            if checkPortListening "${pType}" "${pPort}"; then
                echoContent green "    [${pType^^}] ${pPort} (${pName})${pHop}  ->  正在监听"
            else
                echoContent red "    [${pType^^}] ${pPort} (${pName})${pHop}  ->  未检测到监听！"
            fi
        done
    fi

    # 4. TLS 证书与 Reality 伪装域名探活
    echoContent yellow "\n  [4/5] TLS 证书与 Reality 伪装域名探活"
    if getTlsCertStatus; then
        if [[ "${tlsCertRemainingDays}" =~ ^[0-9]+$ ]] && ((tlsCertRemainingDays <= ${sslRenewalThresholdDays:-30})); then
            echoContent yellow "    TLS 证书   : ${tlsCertSummary} (建议及时续期)"
        else
            echoContent green "    TLS 证书   : ${tlsCertSummary}"
        fi
    else
        echoContent white "    TLS 证书   : ${tlsCertSummary}"
    fi

    local -a sniCandidates=() uniqueSnis=()
    [[ -n "${xrayVLESSRealityServerName}" ]] && sniCandidates+=("${xrayVLESSRealityServerName}")
    [[ -n "${singBoxVLESSRealityVisionServerName}" ]] && sniCandidates+=("${singBoxVLESSRealityVisionServerName}")
    [[ -n "${singBoxVLESSRealityGRPCServerName}" ]] && sniCandidates+=("${singBoxVLESSRealityGRPCServerName}")
    [[ -n "${xrayVLESSRealityXHTTPServerName}" ]] && sniCandidates+=("${xrayVLESSRealityXHTTPServerName}")

    local sni seen existing
    for sni in "${sniCandidates[@]}"; do
        seen=false
        for existing in "${uniqueSnis[@]}"; do
            [[ "${existing}" == "${sni}" ]] && seen=true && break
        done
        [[ "${seen}" == "false" ]] && uniqueSnis+=("${sni}")
    done

    if [[ ${#uniqueSnis[@]} -gt 0 ]]; then
        for sni in "${uniqueSnis[@]}"; do
            checkRealitySniHealth "${sni}"
        done
    else
        echoContent white "    Reality SNI: 未安装 Reality 协议，跳过握手探活"
    fi

    # 5. 云防火墙 / 安全组放行清单
    echoContent yellow "\n  [5/5] 云安全组与本机防火墙放行清单"
    local tcpJoined="" udpJoined="" hopJoined="" portItem
    for portItem in "${tcpPortsList[@]}"; do
        if [[ ",${tcpJoined}," != *",${portItem},"* ]]; then
            tcpJoined="${tcpJoined:+${tcpJoined},}${portItem}"
        fi
    done
    for portItem in "${udpPortsList[@]}"; do
        if [[ ",${udpJoined}," != *",${portItem},"* ]]; then
            udpJoined="${udpJoined:+${udpJoined},}${portItem}"
        fi
    done
    for portItem in "${hopRangeList[@]}"; do
        hopJoined="${hopJoined:+${hopJoined} }${portItem}"
    done

    echoContent skyBlue "    请确认 VPS 云控制台安全组已放行以下端口:"
    echoContent white "      TCP 端口 : ${tcpJoined:-无 (若使用 ACME 证书需额外放行 80)}"
    echoContent white "      UDP 端口 : ${udpJoined:-无}${hopJoined:+ | ${hopJoined}}"

    if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -qi "Status: active"; then
        echoContent white "    本机防火墙 : ufw 运行中"
    elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state 2>/dev/null | grep -qi "running"; then
        echoContent white "    本机防火墙 : firewalld 运行中"
    else
        echoContent white "    本机防火墙 : 无活跃 ufw/firewalld 或由 iptables/nftables 托管"
    fi

    echoContent red "=================================================================="
    read -r -p "按回车键返回主菜单..." _
    menu
}

# 回滚端口管理失败的配置文件、端口跳跃规则并重载服务
rollbackPortChange() {
    local targetFile=$1 targetBackup=$2 targetCore=$3 oldPort=$4 newPort=$5
    local hopChanged=${6:-} hopStartBak=${7:-} hopEndBak=${8:-} hopIntervalBak=${9:-60}
    local rc=0
    if ! cp -pf "${targetBackup}" "${targetFile}" >/dev/null 2>&1; then
        echoContent red " ---> [严重] 无法从备份 ${targetBackup} 恢复 ${targetFile}，已保留备份文件请手动恢复！"
        return 1
    fi
    rm -f "${targetBackup}" >/dev/null 2>&1 || true
    if [[ -n "${hopChanged}" && -n "${hopStartBak}" ]]; then
        deletePortHoppingRules "${hopChanged}" '' '' "${newPort}" >/dev/null 2>&1 || rc=1
        createPortHoppingRules "${hopChanged}" "${hopStartBak}" "${hopEndBak}" "${oldPort}" "${hopIntervalBak}" >/dev/null 2>&1 || rc=1
    fi
    if [[ "${targetCore}" == "nginx" ]]; then
        handleNginx restart >/dev/null 2>&1 || rc=1
    else
        reloadCore >/dev/null 2>&1 || rc=1
    fi
    if ((rc != 0)); then
        echoContent red " ---> [警告] 配置文件已恢复，但端口跳跃规则或核心服务未能完全恢复，请手动检查"
    fi
    return "${rc}"
}

# 端口管理
portManagement() {
    readInstallType
    readInstallProtocolType
    readConfigHostPathUUID
    readSingBoxConfig || return 1
    readNginxSubscribe

    if [[ -z "${coreInstallType}" && -z "${singBoxConfigPath}" && -z "${subscribePort}" ]]; then
        echoContent red "\n ---> 未检测到任何已安装的服务或协议！"
        read -r -p "按回车键返回协议与端口管理..." _
        protocolPortMenu
        return 0
    fi

    echoContent skyBlue "\n=========================== 端口管理 ==========================="
    echoContent yellow "提示：修改端口后，脚本将自动更新配置文件、放行防火墙、重启服务并刷新订阅"
    echoContent red "================================================================"

    collectInstalledPorts

    local -a protocolNames=("${collectedProtoNames[@]}")
    local -a protocolFiles=("${collectedProtoFiles[@]}")
    local -a protocolPorts=("${collectedProtoPorts[@]}")
    local -a protocolTypes=("${collectedProtoTypes[@]}")
    local -a protocolCores=("${collectedProtoCores[@]}")
    local index=${#protocolNames[@]}

    local i
    for ((i = 0; i < index; i++)); do
        echoContent yellow "$((i + 1)). ${protocolNames[i]} 当前端口: ${protocolPorts[i]}${collectedProtoHops[i]}"
    done

    if [[ ${index} -eq 0 ]]; then
        echoContent red " ---> 未找到可管理的协议端口"
        read -r -p "按回车键返回协议与端口管理..." _
        protocolPortMenu
        return 0
    fi

    echoContent red "================================================================"
    echoContent skyBlue "0. 返回协议与端口管理"
    echo
    local selectedIndex
    read -r -p "请选择要修改端口的序号 [0-${index}]: " selectedIndex

    if [[ "${selectedIndex}" == "0" || -z "${selectedIndex}" ]]; then
        protocolPortMenu
        return 0
    fi

    if ! [[ "${selectedIndex}" =~ ^[1-9][0-9]*$ ]] || ((selectedIndex > index)); then
        echoContent red " ---> 输入错误，无效的序号"
        portManagement
        return 0
    fi

    local targetIdx=$((selectedIndex - 1))
    local targetName="${protocolNames[targetIdx]}"
    local targetFile="${protocolFiles[targetIdx]}"
    local oldPort="${protocolPorts[targetIdx]}"
    local targetType="${protocolTypes[targetIdx]}"
    local targetCore="${protocolCores[targetIdx]}"

    echoContent skyBlue "\n正在修改: ${targetName} (当前端口: ${oldPort})"
    local newPort
    read -r -p "请输入新的端口号 (1-65535，留空取消): " newPort

    if [[ -z "${newPort}" ]]; then
        portManagement
        return 0
    fi

    if ! [[ "${newPort}" =~ ^[0-9]{1,5}$ ]] || ((newPort < 1 || newPort > 65535)); then
        echoContent red " ---> 端口必须是 1 到 65535 之间的纯数字！"
        read -r -p "按回车键返回端口管理..." _
        portManagement
        return 0
    fi

    if [[ "${newPort}" == "${oldPort}" ]]; then
        echoContent yellow " ---> 新端口与当前端口相同，无需修改。"
        read -r -p "按回车键返回端口管理..." _
        portManagement
        return 0
    fi

    # 检测目标端口是否已在当前已安装节点端口列表中冲突
    local existingIdx
    for ((existingIdx = 0; existingIdx < index; existingIdx++)); do
        if [[ "${existingIdx}" -ne "${targetIdx}" && "${protocolPorts[existingIdx]}" == "${newPort}" && "${protocolTypes[existingIdx]}" == "${targetType}" ]]; then
            echoContent red " ---> 端口 ${newPort} (${targetType}) 已被本机另一协议 [${protocolNames[existingIdx]}] 使用，请更换端口！"
            read -r -p "按回车键返回端口管理..." _
            portManagement
            return 0
        fi
    done

    # 检测端口占用
    if command -v lsof >/dev/null 2>&1; then
        local portCheck
        if [[ "${targetType}" == "udp" ]]; then
            portCheck=$(lsof -iUDP:"${newPort}" -P -n -sUDP:Idle 2>/dev/null || lsof -iUDP:"${newPort}" -P -n 2>/dev/null)
        else
            portCheck=$(lsof -iTCP:"${newPort}" -sTCP:LISTEN -P -n 2>/dev/null)
        fi
        if [[ -n "${portCheck}" ]]; then
            echoContent red " ---> 警告：检测到端口 ${newPort} 已被其他程序占用，请更换端口！"
            read -r -p "按回车键返回端口管理..." _
            portManagement
            return 0
        fi
    fi

    echoContent skyBlue " ---> 正在更新配置并开放防火墙..."

    local targetBackup="${targetFile}.portmgmt.bak"
    cp -p "${targetFile}" "${targetBackup}" || {
        echoContent red " ---> 配置文件备份失败，已取消修改"
        return 1
    }

    local hopChanged="" hopStartBak="" hopEndBak="" hopIntervalBak=""

    # 修改配置
    if [[ "${targetCore}" == "nginx" ]]; then
        if ! sed -i -E "s/(listen[[:space:]]+(\[::\]:)?)${oldPort}([^0-9]|$)/\1${newPort}\3/g" "${targetFile}" ||
            ! grep -Eq "listen[[:space:]]+(\[::\]:)?${newPort}([^0-9]|$)" "${targetFile}" ||
            grep -Eq "listen[[:space:]]+(\[::\]:)?${oldPort}([^0-9]|$)" "${targetFile}"; then
            if rollbackPortChange "${targetFile}" "${targetBackup}" "${targetCore}" "${oldPort}" "${newPort}"; then
                echoContent red " ---> Nginx 端口配置写入失败，已自动回滚端口至 [${oldPort}]"
            else
                echoContent red " ---> Nginx 端口配置写入失败且自动回滚异常，请检查 ${targetFile} 及备份 ${targetBackup}"
            fi
            return 1
        fi
        local nginxReloadOk=true
        if [[ "${release}" != "alpine" ]]; then
            systemctl reload nginx >/dev/null 2>&1 || handleNginx restart >/dev/null 2>&1 || nginxReloadOk=false
        else
            /etc/init.d/nginx restart >/dev/null 2>&1 || nginxReloadOk=false
        fi
        if [[ "${nginxReloadOk}" != "true" ]]; then
            if rollbackPortChange "${targetFile}" "${targetBackup}" "${targetCore}" "${oldPort}" "${newPort}"; then
                echoContent red " ---> Nginx 重载失败，已回滚端口至 ${oldPort}"
            else
                echoContent red " ---> Nginx 重载失败且自动回滚异常，请检查 ${targetFile} 及备份 ${targetBackup}"
            fi
            read -r -p "按回车键返回端口管理..." _
            portManagement
            return 0
        fi
    elif [[ "${targetCore}" == "xray" ]]; then
        if jq -e '.inbounds[1].protocol == "dokodemo-door"' "${targetFile}" >/dev/null 2>&1; then
            if ! jqUpdateJsonFile "${targetFile}" --argjson p "${newPort}" '.inbounds[1].port = $p'; then
                if rollbackPortChange "${targetFile}" "${targetBackup}" "${targetCore}" "${oldPort}" "${newPort}"; then
                    echoContent red " ---> Xray 端口配置更新失败，已自动回滚端口至 [${oldPort}]"
                else
                    echoContent red " ---> Xray 端口配置更新失败且自动回滚异常，请检查 ${targetFile} 及备份 ${targetBackup}"
                fi
                return 1
            fi
        else
            if ! jqUpdateJsonFile "${targetFile}" --argjson p "${newPort}" '.inbounds[0].port = $p'; then
                if rollbackPortChange "${targetFile}" "${targetBackup}" "${targetCore}" "${oldPort}" "${newPort}"; then
                    echoContent red " ---> Xray 端口配置更新失败，已自动回滚端口至 [${oldPort}]"
                else
                    echoContent red " ---> Xray 端口配置更新失败且自动回滚异常，请检查 ${targetFile} 及备份 ${targetBackup}"
                fi
                return 1
            fi
        fi
    elif [[ "${targetCore}" == "sing-box" ]]; then
        if ! jqUpdateJsonFile "${targetFile}" --argjson p "${newPort}" '.inbounds[0].listen_port = $p'; then
            if rollbackPortChange "${targetFile}" "${targetBackup}" "${targetCore}" "${oldPort}" "${newPort}"; then
                echoContent red " ---> sing-box 端口配置更新失败，已自动回滚端口至 [${oldPort}]"
            else
                echoContent red " ---> sing-box 端口配置更新失败且自动回滚异常，请检查 ${targetFile} 及备份 ${targetBackup}"
            fi
            return 1
        fi
    fi

    # 如果是 Hysteria2 / TUIC 且开着端口跳跃，联动迁移跳跃规则的目标端口
    if [[ "${targetName}" == *"Hysteria2"* ]]; then
        readPortHopping "hysteria2" "${oldPort}"
        if [[ -n "${hysteria2PortHoppingStart}" ]]; then
            echoContent skyBlue " ---> 检测到已开启端口跳跃，正在同步更新端口跳跃目标规则..."
            hopChanged="hysteria2"
            hopStartBak="${hysteria2PortHoppingStart}"
            hopEndBak="${hysteria2PortHoppingEnd}"
            hopIntervalBak="${hysteria2HopInterval:-60}"
            if ! deletePortHoppingRules "hysteria2" '' '' "${oldPort}" ||
                ! createPortHoppingRules "hysteria2" "${hopStartBak}" "${hopEndBak}" "${newPort}" "${hopIntervalBak}"; then
                if rollbackPortChange "${targetFile}" "${targetBackup}" "${targetCore}" "${oldPort}" "${newPort}" "${hopChanged}" "${hopStartBak}" "${hopEndBak}" "${hopIntervalBak}"; then
                    echoContent red " ---> Hysteria2 端口跳跃规则迁移失败，已回滚端口至 ${oldPort}"
                else
                    echoContent red " ---> Hysteria2 端口跳跃规则迁移失败且回滚异常，请检查配置及防火墙规则"
                fi
                read -r -p "按回车键返回端口管理..." _
                portManagement
                return 0
            fi
        fi
    elif [[ "${targetName}" == *"TUIC"* ]]; then
        local hoppingBackend hoppingStart hoppingEnd hoppingTarget hoppingInterval hoppingFamilies hoppingZone
        if loadPortHoppingConfig "tuic" "${oldPort}" && [[ -n "${hoppingStart}" ]]; then
            echoContent skyBlue " ---> 检测到已开启端口跳跃，正在同步更新端口跳跃目标规则..."
            hopChanged="tuic"
            hopStartBak="${hoppingStart}"
            hopEndBak="${hoppingEnd}"
            hopIntervalBak="${hoppingInterval:-60}"
            if ! deletePortHoppingRules "tuic" '' '' "${oldPort}" ||
                ! createPortHoppingRules "tuic" "${hopStartBak}" "${hopEndBak}" "${newPort}" "${hopIntervalBak}"; then
                if rollbackPortChange "${targetFile}" "${targetBackup}" "${targetCore}" "${oldPort}" "${newPort}" "${hopChanged}" "${hopStartBak}" "${hopEndBak}" "${hopIntervalBak}"; then
                    echoContent red " ---> TUIC 端口跳跃规则迁移失败，已回滚端口至 ${oldPort}"
                else
                    echoContent red " ---> TUIC 端口跳跃规则迁移失败且回滚异常，请检查配置及防火墙规则"
                fi
                read -r -p "按回车键返回端口管理..." _
                portManagement
                return 0
            fi
        fi
    fi

    # 防火墙放行新端口
    if ! allowPort "${newPort}" "${targetType}"; then
        if rollbackPortChange "${targetFile}" "${targetBackup}" "${targetCore}" "${oldPort}" "${newPort}" "${hopChanged}" "${hopStartBak}" "${hopEndBak}" "${hopIntervalBak}"; then
            echoContent red " ---> 防火墙放行 ${newPort}/${targetType} 失败，已自动回滚端口至 [${oldPort}]"
        else
            echoContent red " ---> 防火墙放行失败且自动回滚异常，请检查配置及防火墙规则"
        fi
        read -r -p "按回车键返回端口管理..." _
        portManagement
        return 0
    fi
    if [[ "${targetType}" == "tcp" ]] && ! allowPort "${newPort}" "udp"; then
        if rollbackPortChange "${targetFile}" "${targetBackup}" "${targetCore}" "${oldPort}" "${newPort}" "${hopChanged}" "${hopStartBak}" "${hopEndBak}" "${hopIntervalBak}"; then
            echoContent red " ---> 防火墙放行 ${newPort}/udp 失败，已自动回滚端口至 [${oldPort}]"
        else
            echoContent red " ---> 防火墙放行失败且自动回滚异常，请检查配置及防火墙规则"
        fi
        read -r -p "按回车键返回端口管理..." _
        portManagement
        return 0
    fi

    # 重启服务
    echoContent skyBlue " ---> 正在重启核心服务..."
    if ! reloadCore transaction; then
        if rollbackPortChange "${targetFile}" "${targetBackup}" "${targetCore}" "${oldPort}" "${newPort}" "${hopChanged}" "${hopStartBak}" "${hopEndBak}" "${hopIntervalBak}"; then
            echoContent red " ---> 核心服务重启失败，已自动回滚端口至 [${oldPort}]"
        else
            echoContent red " ---> 核心服务重启失败且自动回滚异常，请检查配置及服务状态"
        fi
        read -r -p "按回车键返回端口管理..." _
        portManagement
        return 0
    fi
    rm -f "${targetBackup}"

    # 重新读取配置全局变量并自动刷新订阅
    readInstallType
    readInstallProtocolType
    readConfigHostPathUUID
    readCustomPort
    readSingBoxConfig
    readNginxSubscribe
    local subSyncOk=true
    if [[ -n "${subscribePort}" && -s "/etc/v2ray-agent/subscribe_local/subscribeSalt" ]]; then
        echoContent skyBlue " ---> 正在更新客户端订阅..."
        if ! subscribe false false >/dev/null 2>&1; then
            subSyncOk=false
            echoContent red " ---> 注意：订阅自动刷新失败，请手动执行【账号与订阅管理 -> 生成/更新订阅】"
        fi
    fi

    echoContent green "\n================================================================"
    echoContent green " ---> 成功！${targetName} 端口已由 [${oldPort}] 更改为 [${newPort}]"
    if [[ "${subSyncOk}" == "true" ]]; then
        echoContent green " ---> 服务已正常启动，订阅已自动同步更新！"
        echoContent yellow " ---> 请在 v2rayNG / Clash 等客户端中执行【更新订阅】即可立即生效。"
    else
        echoContent yellow " ---> 服务已重启，但订阅同步未完成，请手动重新生成订阅。"
    fi
    echoContent green "================================================================\n"
    read -r -p "按回车键返回端口管理..." _
    portManagement
}

# 添加新端口
addCorePort() {

    if [[ "${coreInstallType}" == "2" ]]; then
        echoContent red "\n ---> 此功能仅支持Xray-core内核"
        return 1
    fi

    echoContent skyBlue "\n功能 1/${totalProgress} : 添加新端口"
    echoContent red "\n=============================================================="
    echoContent yellow "# 注意事项\n"
    echoContent yellow "支持批量添加"
    echoContent yellow "不影响默认端口的使用"
    echoContent yellow "查看账号时，只会展示默认端口的账号"
    echoContent yellow "不允许有特殊字符，注意逗号的格式"
    echoContent yellow "如已安装hysteria，会同时安装hysteria新端口"
    echoContent yellow "录入示例:2053,2083,2087\n"

    echoContent yellow "1.查看已添加端口"
    echoContent yellow "2.添加端口"
    echoContent yellow "3.删除端口"
    echoContent red "=============================================================="
    read -r -p "请选择:" selectNewPortType
    if [[ "${selectNewPortType}" == "1" ]]; then
        find ${configPath} -name "*dokodemodoor*" | grep -v "hysteria" | awk -F "[c][o][n][f][/]" '{print $2}' | awk -F "[_]" '{print $4}' | awk -F "[.]" '{print ""NR""":"$1}'
        return 0
    elif [[ "${selectNewPortType}" == "2" ]]; then
        read -r -p "请输入端口号:" newPort
        read -r -p "请输入默认的端口号，同时会更改订阅端口以及节点端口，[回车]默认443:" defaultPort

        local validatedPort
        [[ "${newPort}" =~ ^[0-9]+(,[0-9]+)*$ ]] || return 1
        while IFS= read -r validatedPort; do
            [[ "${validatedPort}" =~ ^[0-9]{1,5}$ ]] &&
                ((10#${validatedPort} >= 1 && 10#${validatedPort} <= 65535)) || return 1
        done < <(printf '%s\n' "${newPort}" | tr ',' '\n')
        if [[ -n "${defaultPort}" ]]; then
            [[ "${defaultPort}" =~ ^[0-9]{1,5}$ ]] &&
                ((10#${defaultPort} >= 1 && 10#${defaultPort} <= 65535)) || return 1
            defaultPort=$((10#${defaultPort}))
            find "${configPath}" -maxdepth 1 -type f -name '02_dokodemodoor_inbounds_*_default.json' -delete
        fi

        if [[ -n "${newPort}" ]]; then

            while read -r port; do
                port=$((10#${port}))
                rm -f "${configPath}02_dokodemodoor_inbounds_${port}.json" \
                    "${configPath}02_dokodemodoor_inbounds_${port}_default.json" \
                    "${configPath}02_dokodemodoor_inbounds_hysteria_${port}.json"

                local fileName=
                local hysteriaFileName=
                if [[ -n "${defaultPort}" && "${port}" == "${defaultPort}" ]]; then
                    fileName="${configPath}02_dokodemodoor_inbounds_${port}_default.json"
                else
                    fileName="${configPath}02_dokodemodoor_inbounds_${port}.json"
                fi

                if [[ -n ${hysteriaPort} ]]; then
                    hysteriaFileName="${configPath}02_dokodemodoor_inbounds_hysteria_${port}.json"
                fi

                # 开放端口
                allowPort "${port}"
                allowPort "${port}" "udp"

                local settingsPort=443
                if [[ -n "${customPort}" ]]; then
                    settingsPort=${customPort}
                fi

                if [[ -n ${hysteriaFileName} ]]; then
                    cat <<EOF >"${hysteriaFileName}"
{
  "inbounds": [
	{
	  "listen": "0.0.0.0",
	  "port": ${port},
	  "protocol": "dokodemo-door",
	  "settings": {
		"address": "127.0.0.1",
		"port": ${hysteriaPort},
		"network": "udp",
		"followRedirect": false
	  },
	  "tag": "dokodemo-door-newPort-hysteria-${port}"
	}
  ]
}
EOF
                fi
                cat <<EOF >"${fileName}"
{
  "inbounds": [
	{
	  "listen": "0.0.0.0",
	  "port": ${port},
	  "protocol": "dokodemo-door",
	  "settings": {
		"address": "127.0.0.1",
		"port": ${settingsPort},
		"network": "tcp",
		"followRedirect": false
	  },
	  "tag": "dokodemo-door-newPort-${port}"
	}
  ]
}
EOF
            done < <(echo "${newPort}" | tr ',' '\n')

            echoContent green " ---> 添加完毕"
            reloadCore
            addCorePort
        fi
    elif [[ "${selectNewPortType}" == "3" ]]; then
        find ${configPath} -name "*dokodemodoor*" | grep -v "hysteria" | awk -F "[c][o][n][f][/]" '{print $2}' | awk -F "[_]" '{print $4}' | awk -F "[.]" '{print ""NR""":"$1}'
        read -r -p "请输入要删除的端口编号:" portIndex
        local dokoConfig
        dokoConfig=$(find ${configPath} -name "*dokodemodoor*" | grep -v "hysteria" | awk -F "[c][o][n][f][/]" '{print $2}' | awk -F "[_]" '{print $4}' | awk -F "[.]" '{print ""NR""":"$1}' | grep "^${portIndex}:")
        if [[ -n "${dokoConfig}" ]]; then
            rm "${configPath}02_dokodemodoor_inbounds_$(echo "${dokoConfig}" | awk -F "[:]" '{print $2}').json"
            local hysteriaDokodemodoorFilePath=

            hysteriaDokodemodoorFilePath="${configPath}02_dokodemodoor_inbounds_hysteria_$(echo "${dokoConfig}" | awk -F "[:]" '{print $2}').json"
            if [[ -f "${hysteriaDokodemodoorFilePath}" ]]; then
                rm "${hysteriaDokodemodoorFilePath}"
            fi

            reloadCore
            addCorePort
        else
            echoContent yellow "\n ---> 编号输入错误，请重新选择"
            addCorePort
        fi
    fi
}

# 卸载脚本
unInstall() {
    echoContent red "\n======================== 卸载确认 ============================"
    echoContent yellow "  即将卸载并清理以下内容:"
    echoContent white  "    • systemd/OpenRC 核心服务 (xray / sing-box)"
    echoContent white  "    • 本机端口跳跃防火墙规则"
    echoContent white  "    • 脚本配置的定时任务与快捷命令 (/usr/bin/vasma, /usr/sbin/vasma)"
    echoContent white  "    • /etc/v2ray-agent 下核心与订阅配置（自动保留存在 *.crt/*.key 的 /etc/v2ray-agent/tls）"
    echoContent white  "    • 脚本写入的 Nginx 站点配置 (alone.conf / subscribe.conf 等) 与伪装静态站"
    echoContent red "==============================================================\n"
    read -r -p "是否确认卸载安装内容？[y/n]:" unInstallStatus
    if [[ "${unInstallStatus}" != "y" ]]; then
        echoContent green " ---> 放弃卸载"
        scriptMaintainMenu
        return 0
    fi
    removeAllPortHopping || {
        echoContent red " ---> 端口跳跃清理失败，已停止卸载，请检查防火墙后重试"
        return 1
    }
    # checkBTPanel
    echoContent yellow " ---> 脚本不会删除acme相关配置，删除请手动执行 [rm -rf /root/.acme.sh]"
    if ! handleNginx stop; then
        echoContent red " ---> 停止Nginx失败，已停止卸载，请先排查Nginx状态"
        return 1
    fi
    echoContent green " ---> 停止Nginx成功"
    removeCoreService xray || {
        echoContent red " ---> Xray service清理失败，已停止卸载"
        return 1
    }
    removeCoreService sing-box || {
        echoContent red " ---> sing-box service清理失败，已停止卸载"
        return 1
    }

    # 清理脚本创建的定时任务
    if command -v crontab >/dev/null 2>&1 && crontab -l 2>/dev/null | grep -q "/etc/v2ray-agent/"; then
        crontab -l 2>/dev/null | grep -v "/etc/v2ray-agent/" | crontab - 2>/dev/null || true
        echoContent green " ---> 清理定时任务完成"
    fi

    # 保留证书文件（/root/.acme.sh 与 /etc/v2ray-agent/tls 下的证书），彻底清理其余所有目录与配置
    if [[ -d "/etc/v2ray-agent/tls" ]] && [[ -n $(find /etc/v2ray-agent/tls -type f \( -name "*.crt" -o -name "*.key" \) 2>/dev/null) ]]; then
        rm -f /etc/v2ray-agent/tls/acme.log >/dev/null 2>&1
        find /etc/v2ray-agent -mindepth 1 -maxdepth 1 ! -name "tls" -exec rm -rf {} + 2>/dev/null
        echoContent green " ---> 已保留 /etc/v2ray-agent/tls 证书文件，其余组件与配置已全部删除"
    else
        rm -rf /etc/v2ray-agent
    fi

    rm -rf "${nginxConfigPath}alone.conf" >/dev/null 2>&1
    rm -rf "${nginxConfigPath}checkPortOpen.conf" >/dev/null 2>&1
    rm -rf "${nginxConfigPath}sing_box_VMess_HTTPUpgrade.conf" >/dev/null 2>&1
    rm -rf "${nginxConfigPath}00-server-names-hash.conf" >/dev/null 2>&1

    unInstallSubscribe || return 1

    if [[ -n "${nginxStaticPath}" && "${nginxStaticPath}" != "/" && -d "${nginxStaticPath}" && -f "${nginxStaticPath}/check" ]]; then
        rm -rf "${nginxStaticPath}"
        echoContent green " ---> 删除伪装网站完成"
    fi

    rm -rf /usr/bin/vasma /usr/sbin/vasma
    echoContent green " ---> 卸载快捷方式完成"
    echoContent green " ---> 卸载v2ray-agent脚本完成"
}

# CDN节点管理
manageCDN() {
    echoContent skyBlue "\n进度 $1/1 : CDN节点管理"
    local setCDNDomain=

    if echo "${currentInstallProtocolType}" | grep -qE ",1,|,2,|,3,|,5,|,11,"; then
        echoContent red "=============================================================="
        echoContent yellow "# 注意事项"
        echoContent yellow "\n教程地址:"
        echoContent skyBlue "https://www.v2ray-agent.com/archives/cloudflarezi-xuan-ip"
        echoContent red "\n如对Cloudflare优化不了解，请不要使用"

        echoContent yellow "1.CNAME www.digitalocean.com"
        echoContent yellow "2.CNAME who.int"
        echoContent yellow "3.CNAME blog.hostmonit.com"
        echoContent yellow "4.CNAME www.visa.com.hk"
        echoContent yellow "5.手动输入[可输入多个，比如: 1.1.1.1,1.1.2.2,cloudflare.com 逗号分隔]"
        echoContent yellow "6.移除CDN节点"
        echoContent skyBlue "--------------------------------------------------------------"
        echoContent skyBlue "0.返回站点与证书管理"
        echoContent red "=============================================================="
        read -r -p "请选择 [0-6]: " selectCDNType
        case ${selectCDNType} in
        0 | "")
            siteCertMenu
            return 0
            ;;
        1)
            setCDNDomain="www.digitalocean.com"
            ;;
        2)
            setCDNDomain="who.int"
            ;;
        3)
            setCDNDomain="blog.hostmonit.com"
            ;;
        4)
            setCDNDomain="www.visa.com.hk"
            ;;
        5)
            read -r -p "请输入想要自定义CDN IP或者域名 (留空取消):" setCDNDomain
            if [[ -z "${setCDNDomain}" ]]; then
                manageCDN 1
                return 0
            fi
            ;;
        6)
            echo >/etc/v2ray-agent/cdn
            echoContent green " ---> 移除成功"
            read -r -p "按回车键返回站点与证书管理..." _
            siteCertMenu
            return 0
            ;;
        *)
            echoContent red " ---> 选择错误，请重新输入 [0-6]"
            manageCDN 1
            return 0
            ;;
        esac

        if [[ -n "${setCDNDomain}" ]]; then
            echo >/etc/v2ray-agent/cdn
            echo "${setCDNDomain}" >"/etc/v2ray-agent/cdn"
            echoContent green " ---> 修改CDN成功"
            subscribe false false
            read -r -p "按回车键返回站点与证书管理..." _
            siteCertMenu
        else
            echoContent red " ---> 不可以为空，请重新输入"
            manageCDN 1
        fi
    else
        echoContent yellow "\n教程地址:"
        echoContent skyBlue "https://www.v2ray-agent.com/archives/cloudflarezi-xuan-ip\n"
        echoContent red " ---> 未检测到可以使用的协议，仅支持ws、grpc、HTTPUpgrade相关的协议"
        read -r -p "按回车键返回站点与证书管理..." _
        siteCertMenu
    fi
}
# 自定义uuid
customUUID() {
    read -r -p "请输入合法的UUID，[回车]随机UUID:" currentCustomUUID
    echo
    if [[ -z "${currentCustomUUID}" ]]; then
        if [[ "${selectInstallType}" == "1" || "${coreInstallType}" == "1" ]]; then
            currentCustomUUID=$(${ctlPath} uuid)
        elif [[ "${selectInstallType}" == "2" || "${coreInstallType}" == "2" ]]; then
            currentCustomUUID=$(${ctlPath} generate uuid)
        fi

        echoContent yellow "uuid：${currentCustomUUID}\n"

    else
        if ! isValidUUID "${currentCustomUUID}"; then
            echoContent red " ---> UUID 格式不合法（需标准 8-4-4-4-12 十六进制）"
            return 1
        fi
        local checkUUID=
        if [[ "${coreInstallType}" == "1" ]]; then
            local referenceConfig
            referenceConfig=$(getXrayAccountReferenceConfig) || return 1
            checkUUID=$(jq -r --arg currentUUID "$currentCustomUUID" '(.inbounds[0].settings.clients // .inbounds[1].settings.clients // .inbounds[0].settings.users)[]? | select(.id == $currentUUID or .password == $currentUUID or .auth == $currentUUID) | .email // .name' "${referenceConfig}")
        elif [[ "${coreInstallType}" == "2" ]]; then
            checkUUID=$(jq -r --arg currentUUID "$currentCustomUUID" ".inbounds[0].users[] | select(.uuid == \$currentUUID) | .name//.username" ${configPath}${frontingType}.json)
        fi

        if [[ -n "${checkUUID}" ]]; then
            echoContent red " ---> UUID不可重复"
            return 1
        fi
    fi
}

# 自定义email
customUserEmail() {
    while :; do
        read -r -p "请输入合法的email (仅支持字母/数字/._@-，[回车]随机email):" currentCustomEmail
        echo
        if [[ -z "${currentCustomEmail}" ]]; then
            currentCustomEmail="${currentCustomUUID}"
            echoContent yellow "email: ${currentCustomEmail}\n"
            break
        fi
        if ! [[ "${currentCustomEmail}" =~ ^[A-Za-z0-9._@-]+$ ]]; then
            echoContent red " ---> email格式不合法，仅允许字母、数字及 . _ @ -"
            continue
        fi
        local checkEmail=
        local currentEmailKey
        currentEmailKey=$(accountUserKey "${currentCustomEmail}")
        if [[ "${coreInstallType}" == "1" ]]; then
            local referenceConfig
            referenceConfig=$(getXrayAccountReferenceConfig) || return 1
            checkEmail=$(jq -r --arg currentEmail "$currentEmailKey" '(.inbounds[0].settings.clients // .inbounds[1].settings.clients // .inbounds[0].settings.users)[]? | select((.email // .name // "") | split("-")[0] == $currentEmail) | .email // .name' "${referenceConfig}")
        elif [[ "${coreInstallType}" == "2" ]]; then
            checkEmail=$(jq -r --arg currentEmail "$currentEmailKey" '.inbounds[0].users[]? | select((.name // .username // "") | split("-")[0] == $currentEmail) | .name // .username' "${configPath}${frontingType}.json")
        fi

        if [[ -n "${checkEmail}" ]]; then
            echoContent red " ---> email不可重复"
            return 1
        fi
        break
    done
}

# addUser 事务回滚辅助：恢复备份配置并在全部成功后再清理临时目录
rollbackAddUserConfigs() {
    local backupDir=$1
    local rc=0
    if [[ -d "${backupDir}/primary" ]] && compgen -G "${backupDir}/primary/*.json" >/dev/null; then
        if ! cp -pf "${backupDir}/primary/"*.json "${configPath}" 2>/dev/null; then
            rc=1
        fi
    fi
    if [[ -d "${backupDir}/singbox" && -n "${singBoxConfigPath}" ]] && compgen -G "${backupDir}/singbox/*.json" >/dev/null; then
        if ! cp -pf "${backupDir}/singbox/"*.json "${singBoxConfigPath}" 2>/dev/null; then
            rc=1
        fi
    fi
    if ((rc != 0)); then
        echoContent red " ---> [严重] 无法从临时备份 ${backupDir} 完整恢复配置，已保留备份目录请手动检查"
        return 1
    fi
    rm -rf "${backupDir}"
    return 0
}

# 添加用户
addUser() {
    read -r -p "请输入要添加的用户数量 (留空取消):" userNum
    echo
    if [[ -z "${userNum}" ]]; then
        return 0
    fi
    if ! [[ "${userNum}" =~ ^[1-9][0-9]*$ ]]; then
        echoContent red " ---> 输入有误，请输入正整数"
        return 1
    fi
    local userConfig=
    if [[ "${coreInstallType}" == "1" ]]; then
        userConfig=".inbounds[0].settings.clients"
    elif [[ "${coreInstallType}" == "2" ]]; then
        userConfig=".inbounds[0].users"
    fi
    local backupDir
    backupDir=$(mktemp -d /tmp/v2ray-agent-adduser.XXXXXX) || {
        echoContent red " ---> 创建临时备份目录失败，已取消添加"
        return 1
    }
    mkdir -p "${backupDir}/primary"
    cp -pf "${configPath}"*.json "${backupDir}/primary/" 2>/dev/null || true
    if [[ -n "${singBoxConfigPath}" && -d "${singBoxConfigPath}" && "${singBoxConfigPath}" != "${configPath}" ]]; then
        mkdir -p "${backupDir}/singbox"
        cp -pf "${singBoxConfigPath}"*.json "${backupDir}/singbox/" 2>/dev/null || true
    fi
    local addUserFailed=false
    while [[ ${userNum} -gt 0 ]]; do
        readConfigHostPathUUID
        local users=
        ((userNum--)) || true

        customUUID || { addUserFailed=true; break; }
        customUserEmail || { addUserFailed=true; break; }

        uuid=${currentCustomUUID}
        email=${currentCustomEmail}

        # VLESS TCP
        if echo "${currentInstallProtocolType}" | grep -q ",0,"; then
            local clients=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 0 "${uuid}" "${email}")
            elif [[ "${coreInstallType}" == "2" ]]; then
                clients=$(initSingBoxClients 0 "${uuid}" "${email}")
            fi
            jqUpdateJsonFile "${configPath}02_VLESS_TCP_inbounds.json" --argjson clients "${clients}" "${userConfig} = \$clients" || { addUserFailed=true; break; }
        fi

        # VLESS WS
        if echo "${currentInstallProtocolType}" | grep -q ",1,"; then
            local clients=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 1 "${uuid}" "${email}")
            elif [[ "${coreInstallType}" == "2" ]]; then
                clients=$(initSingBoxClients 1 "${uuid}" "${email}")
            fi

            jqUpdateJsonFile "${configPath}03_VLESS_WS_inbounds.json" --argjson clients "${clients}" "${userConfig} = \$clients" || { addUserFailed=true; break; }
        fi

        # VLESS XHTTP TLS tunnel
        if echo "${currentInstallProtocolType}" | grep -q ",14," && [[ -f "${configPath}14_VLESS_XHTTP_TLS_inbounds.json" ]]; then
            local clients
            clients=$(initXrayClients 14 "${uuid}" "${email}")
            jqUpdateJsonFile "${configPath}14_VLESS_XHTTP_TLS_inbounds.json" --argjson clients "${clients}" '.inbounds[0].settings.clients = $clients' || { addUserFailed=true; break; }
        fi
        # VLESS Reality XHTTP
        if echo "${currentInstallProtocolType}" | grep -q ",12," && [[ -f "${configPath}12_VLESS_XHTTP_inbounds.json" ]]; then
            local clients
            clients=$(initXrayClients 12 "${uuid}" "${email}")
            jqUpdateJsonFile "${configPath}12_VLESS_XHTTP_inbounds.json" --argjson clients "${clients}" '.inbounds[0].settings.clients = $clients' || { addUserFailed=true; break; }
        fi

        # trojan grpc
        if echo "${currentInstallProtocolType}" | grep -q ",2,"; then
            local clients=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 2 "${uuid}" "${email}")
            elif [[ "${coreInstallType}" == "2" ]]; then
                clients=$(initSingBoxClients 2 "${uuid}" "${email}")
            fi

            jqUpdateJsonFile "${configPath}04_trojan_gRPC_inbounds.json" --argjson clients "${clients}" "${userConfig} = \$clients" || { addUserFailed=true; break; }
        fi
        # VMess WS
        if echo "${currentInstallProtocolType}" | grep -q ",3,"; then
            local clients=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 3 "${uuid}" "${email}")
            elif [[ "${coreInstallType}" == "2" ]]; then
                clients=$(initSingBoxClients 3 "${uuid}" "${email}")
            fi

            jqUpdateJsonFile "${configPath}05_VMess_WS_inbounds.json" --argjson clients "${clients}" "${userConfig} = \$clients" || { addUserFailed=true; break; }
        fi
        # trojan tcp
        if echo "${currentInstallProtocolType}" | grep -q ",4,"; then
            local clients=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 4 "${uuid}" "${email}")
            elif [[ "${coreInstallType}" == "2" ]]; then
                clients=$(initSingBoxClients 4 "${uuid}" "${email}")
            fi
            jqUpdateJsonFile "${configPath}04_trojan_TCP_inbounds.json" --argjson clients "${clients}" "${userConfig} = \$clients" || { addUserFailed=true; break; }
        fi

        # vless grpc
        if echo "${currentInstallProtocolType}" | grep -q ",5,"; then
            local clients=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 5 "${uuid}" "${email}")
            elif [[ "${coreInstallType}" == "2" ]]; then
                clients=$(initSingBoxClients 5 "${uuid}" "${email}")
            fi
            jqUpdateJsonFile "${configPath}06_VLESS_gRPC_inbounds.json" --argjson clients "${clients}" "${userConfig} = \$clients" || { addUserFailed=true; break; }
        fi

        # vless reality vision
        if echo "${currentInstallProtocolType}" | grep -q ",7,"; then
            local clients=
            local realityUserConfig=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 7 "${uuid}" "${email}")
                realityUserConfig=".inbounds[1].settings.clients"
            elif [[ "${coreInstallType}" == "2" ]]; then
                clients=$(initSingBoxClients 7 "${uuid}" "${email}")
                realityUserConfig=".inbounds[0].users"
            fi
            jqUpdateJsonFile "${configPath}07_VLESS_vision_reality_inbounds.json" --argjson clients "${clients}" "${realityUserConfig} = \$clients" || { addUserFailed=true; break; }
        fi

        # vless reality grpc
        if echo "${currentInstallProtocolType}" | grep -q ",8,"; then
            local clients=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 8 "${uuid}" "${email}")
            elif [[ "${coreInstallType}" == "2" ]]; then
                clients=$(initSingBoxClients 8 "${uuid}" "${email}")
            fi
            jqUpdateJsonFile "${configPath}08_VLESS_vision_gRPC_inbounds.json" --argjson clients "${clients}" "${userConfig} = \$clients" || { addUserFailed=true; break; }
        fi

        # hysteria2
        if echo ${currentInstallProtocolType} | grep -q ",6,"; then
            local clients=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 6 "${uuid}" "${email}")
                jqUpdateJsonFile "${configPath}06_hysteria2_inbounds.json" --argjson clients "${clients}" '.inbounds[0].settings.users = $clients' || { addUserFailed=true; break; }
            elif [[ -n "${singBoxConfigPath}" ]]; then
                clients=$(initSingBoxClients 6 "${uuid}" "${email}")
                jqUpdateJsonFile "${singBoxConfigPath}06_hysteria2_inbounds.json" --argjson clients "${clients}" '.inbounds[0].users = $clients' || { addUserFailed=true; break; }
            fi
        fi

        # tuic
        if echo ${currentInstallProtocolType} | grep -q ",9,"; then
            local clients=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 9 "${uuid}" "${email}")
            elif [[ "${coreInstallType}" == "2" ]]; then
                clients=$(initSingBoxClients 9 "${uuid}" "${email}")
            fi

            jqUpdateJsonFile "${singBoxConfigPath}09_tuic_inbounds.json" --argjson clients "${clients}" '.inbounds[0].users = $clients' || { addUserFailed=true; break; }
        fi
        # naive
        if echo ${currentInstallProtocolType} | grep -q ",10,"; then
            local clients=
            clients=$(initSingBoxClients 10 "${uuid}" "${email}")
            jqUpdateJsonFile "${singBoxConfigPath}10_naive_inbounds.json" --argjson clients "${clients}" '.inbounds[0].users = $clients' || { addUserFailed=true; break; }
        fi
        # VMess WS
        if echo "${currentInstallProtocolType}" | grep -q ",11,"; then
            local clients=
            if [[ "${coreInstallType}" == "1" ]]; then
                clients=$(initXrayClients 11 "${uuid}" "${email}")
            elif [[ "${coreInstallType}" == "2" ]]; then
                clients=$(initSingBoxClients 11 "${uuid}" "${email}")
            fi

            jqUpdateJsonFile "${configPath}11_VMess_HTTPUpgrade_inbounds.json" --argjson clients "${clients}" "${userConfig} = \$clients" || { addUserFailed=true; break; }
        fi
        # anytls
        if echo "${currentInstallProtocolType}" | grep -q ",13,"; then
            local clients=
            clients=$(initSingBoxClients 13 "${uuid}" "${email}")

            jqUpdateJsonFile "${configPath}13_anytls_inbounds.json" --argjson clients "${clients}" "${userConfig} = \$clients" || { addUserFailed=true; break; }
        fi
    done
    if [[ "${addUserFailed}" == "true" ]]; then
        rollbackAddUserConfigs "${backupDir}"
        echoContent red " ---> 用户配置写入失败，已自动回滚原有配置"
        return 1
    fi
    if ! reloadCore transaction; then
        rollbackAddUserConfigs "${backupDir}"
        reloadCore >/dev/null 2>&1 || true
        echoContent red " ---> 核心服务重载失败，已自动回滚原有用户配置"
        return 1
    fi
    rm -rf "${backupDir}"
    echoContent green " ---> 添加完成"
    readNginxSubscribe
    if [[ -n "${subscribePort}" ]]; then
        subscribe false || return 1
    fi
    manageAccount 1
}
# 移除用户
removeUser() {

    local delUserIndex=
    local uuid=
    local referenceConfig=
    if [[ "${coreInstallType}" == "1" ]]; then
        referenceConfig=$(getXrayAccountReferenceConfig) || {
            echoContent red " ---> 未找到可管理的Xray用户配置"
            return 1
        }
        jq -r -c '(.inbounds[0].settings.clients // .inbounds[1].settings.clients // .inbounds[0].settings.users)[]?|(.email // .name)' "${referenceConfig}" | awk '{print NR""":"$0}'
        read -r -p "请选择要删除的用户编号[仅支持单个删除]:" delUserIndex
        if ! delUserIndex=$(jq -enr --arg index "${delUserIndex}" \
            --argjson count "$(jq '(.inbounds[0].settings.clients // .inbounds[1].settings.clients // .inbounds[0].settings.users) | length' "${referenceConfig}")" '
              select($index | test("^[0-9]+$")) | ($index | tonumber) |
              select(. >= 1 and . <= $count) | . - 1'); then
            echoContent red " ---> 选择错误"
            return 1
        else
            uuid=$(jq -r --argjson index "${delUserIndex}" '(.inbounds[0].settings.clients // .inbounds[1].settings.clients // .inbounds[0].settings.users)[$index].id // (.inbounds[0].settings.clients // .inbounds[1].settings.clients // .inbounds[0].settings.users)[$index].password // (.inbounds[0].settings.users // [])[ $index ].auth // empty' "${referenceConfig}")
            [[ -n "${uuid}" ]] || {
                echoContent red " ---> 无法读取所选用户的UUID"
                return 1
            }
        fi
        if ! deleteXrayUserByUUID "${uuid}"; then
            echoContent red " ---> 删除用户失败，请检查上方错误信息"
            return 1
        fi
        echoContent green " ---> 删除用户完成"
        readNginxSubscribe
        if [[ -n "${subscribePort}" ]]; then
            subscribe false || echoContent red " ---> 用户已删除，但订阅刷新失败"
        fi
        manageAccount 1
        return
    elif [[ "${coreInstallType}" == "2" ]]; then
        jq -r -c .inbounds[0].users[].name//.inbounds[0].users[].username ${configPath}${frontingType:-$frontingTypeReality}.json | awk '{print NR""":"$0}'
        read -r -p "请选择要删除的用户编号[仅支持单个删除]:" delUserIndex
        local singBoxReferenceConfig="${configPath}${frontingType:-$frontingTypeReality}.json"
        if ! delUserIndex=$(jq -enr --arg index "${delUserIndex}" \
            --argjson count "$(jq '.inbounds[0].users | length' "${singBoxReferenceConfig}")" '
              select($index | test("^[0-9]+$")) | ($index | tonumber) |
              select(. >= 1 and . <= $count) | . - 1'); then
            echoContent red " ---> 选择错误"
            return 1
        fi
    fi

    if [[ -n "${delUserIndex}" && "${coreInstallType}" == 2 ]]; then
        local userFile
        for userFile in "${configPath}"*_inbounds.json; do
            [[ -f "$userFile" ]] || continue
            socks5OutboundCheckUserRemoval sing-box "$userFile" index "$delUserIndex" || return 1
        done
    fi
    if [[ -n "${delUserIndex}" ]]; then

        if [[ "${coreInstallType}" != "1" ]] && echo ${currentInstallProtocolType} | grep -q ",0,"; then
            jqUpdateJsonFile "${configPath}02_VLESS_TCP_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].settings.clients[$idx]//.inbounds[0].users[$idx])' || return 1
        fi
        if [[ "${coreInstallType}" != "1" ]] && echo ${currentInstallProtocolType} | grep -q ",1,"; then
            jqUpdateJsonFile "${configPath}03_VLESS_WS_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].settings.clients[$idx]//.inbounds[0].users[$idx])' || return 1
        fi

        if [[ "${coreInstallType}" != "1" ]] && echo ${currentInstallProtocolType} | grep -q ",2,"; then
            jqUpdateJsonFile "${configPath}04_trojan_gRPC_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].settings.clients[$idx]//.inbounds[0].users[$idx])' || return 1
        fi

        if [[ "${coreInstallType}" != "1" ]] && echo ${currentInstallProtocolType} | grep -q ",3,"; then
            jqUpdateJsonFile "${configPath}05_VMess_WS_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].settings.clients[$idx]//.inbounds[0].users[$idx])' || return 1
        fi

        if [[ "${coreInstallType}" != "1" ]] && echo ${currentInstallProtocolType} | grep -q ",5,"; then
            jqUpdateJsonFile "${configPath}06_VLESS_gRPC_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].settings.clients[$idx]//.inbounds[0].users[$idx])' || return 1
        fi

        if [[ "${coreInstallType}" != "1" ]] && echo ${currentInstallProtocolType} | grep -q ",4,"; then
            jqUpdateJsonFile "${configPath}04_trojan_TCP_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].settings.clients[$idx]//.inbounds[0].users[$idx])' || return 1
        fi

        if echo ${currentInstallProtocolType} | grep -q ",6,"; then
            if [[ "${coreInstallType}" == "1" ]]; then
                jqUpdateJsonFile "${configPath}06_hysteria2_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].settings.users[$idx])' || return 1
            else
                jqUpdateJsonFile "${singBoxConfigPath}06_hysteria2_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].users[$idx])' || return 1
            fi
        fi
        if [[ "${coreInstallType}" != "1" ]] && echo ${currentInstallProtocolType} | grep -q ",7,"; then
            jqUpdateJsonFile "${configPath}07_VLESS_vision_reality_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[1].settings.clients[$idx]//.inbounds[0].users[$idx])' || return 1
        fi
        if [[ "${coreInstallType}" != "1" ]] && echo ${currentInstallProtocolType} | grep -q ",8,"; then
            jqUpdateJsonFile "${configPath}08_VLESS_vision_gRPC_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].settings.clients[$idx]//.inbounds[0].users[$idx])' || return 1
        fi

        if echo ${currentInstallProtocolType} | grep -q ",9,"; then
            jqUpdateJsonFile "${singBoxConfigPath}09_tuic_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].users[$idx])' || return 1
        fi
        if echo ${currentInstallProtocolType} | grep -q ",10,"; then
            jqUpdateJsonFile "${singBoxConfigPath}10_naive_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].users[$idx])' || return 1
        fi
        # VMess HTTPUpgrade
        if [[ "${coreInstallType}" != "1" ]] && echo ${currentInstallProtocolType} | grep -q ",11,"; then
            jqUpdateJsonFile "${singBoxConfigPath}11_VMess_HTTPUpgrade_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].users[$idx])' || return 1
        fi
        # AnyTLS
        if echo ${currentInstallProtocolType} | grep -q ",13,"; then
            jqUpdateJsonFile "${singBoxConfigPath}13_anytls_inbounds.json" --argjson idx "${delUserIndex}" 'del(.inbounds[0].users[$idx])' || return 1
        fi
        if ! reloadCore transaction; then
            echoContent red " ---> 用户已删除，但核心重载失败，请检查配置后手动重启"
            return 1
        fi
        readNginxSubscribe
        if [[ -n "${subscribePort}" ]]; then
            subscribe false
        fi
    fi
    manageAccount 1
}
# 更新脚本
updateV2RayAgent() {
    echoContent skyBlue "\n进度  $1/${totalProgress} : 更新v2ray-agent脚本"
    local scriptTemp
    scriptTemp=$(mktemp /etc/v2ray-agent/.install.XXXXXX) || return 1
    if ! wget --no-cache -q -O "${scriptTemp}" "https://raw.githubusercontent.com/BG666888/v2ray-agent/master/install.sh?t=$(date +%s)" ||
        [[ ! -s "${scriptTemp}" ]] || ! bash -n "${scriptTemp}"; then
        rm -f "${scriptTemp}"
        echoContent red " ---> 脚本下载或校验失败，保留当前版本"
        return 1
    fi
    if ! chmod 700 "${scriptTemp}" || ! mv -f "${scriptTemp}" /etc/v2ray-agent/install.sh; then
        rm -f "${scriptTemp}"
        return 1
    fi
    local version
    version=$(grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+(-pr[0-9]+)?' "/etc/v2ray-agent/install.sh" | head -n 1)
    aliasInstall

    echoContent green "\n ---> 更新完毕"
    echoContent yellow " ---> 请手动执行 [vasma] 打开脚本"
    echoContent green " ---> 当前版本：${version}\n"
    echoContent yellow "如更新不成功，请手动执行下面命令\n"
    echoContent skyBlue "wget -P /root -N \"https://raw.githubusercontent.com/BG666888/v2ray-agent/master/install.sh?t=\$(date +%s)\" && chmod 700 /root/install.sh && /root/install.sh"
    echo
    exit 0
}

# 防火墙
handleFirewall() {
    if systemctl status ufw 2>/dev/null | grep -q "active (exited)" && [[ "$1" == "stop" ]]; then
        systemctl stop ufw >/dev/null 2>&1
        systemctl disable ufw >/dev/null 2>&1
        echoContent green " ---> ufw关闭成功"

    fi

    if systemctl status firewalld 2>/dev/null | grep -q "active (running)" && [[ "$1" == "stop" ]]; then
        systemctl stop firewalld >/dev/null 2>&1
        systemctl disable firewalld >/dev/null 2>&1
        echoContent green " ---> firewalld关闭成功"
    fi
}

# 安装BBR
bbrInstall() {
    echoContent red "\n=============================================================="
    echoContent green "  提示：推荐优先使用系统原生 sysctl 开启 BBR+FQ（无第三方依赖）"
    echoContent green "  选项 2 为 [ylx2016] 开源内核调优脚本 (github.com/ylx2016/Linux-NetSpeed)"
    echoContent yellow "  1. 一键开启系统原生 BBR + FQ 队列调度【推荐】"
    echoContent yellow "  2. 下载运行 ylx2016 内核调优脚本 (含原版 BBR+FQ / 魔改)"
    echoContent skyBlue "  0. 返回主菜单"
    echoContent red "=============================================================="
    read -r -p "请选择 [0-2]: " installBBRStatus
    if [[ "${installBBRStatus}" == "1" ]]; then
        mkdir -p /etc/sysctl.d
        cat <<'EOF' >/etc/sysctl.d/99-bbr.conf
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
EOF
        if sysctl -p /etc/sysctl.d/99-bbr.conf >/dev/null 2>&1 || sysctl --system >/dev/null 2>&1; then
            echoContent green " ---> 原生 BBR+FQ 已启用，当前状态: $(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null) ($(sysctl -n net.core.default_qdisc 2>/dev/null))"
        else
            echoContent red " ---> sysctl 应用失败，当前内核可能过旧不支持 BBR，可尝试选项 2"
        fi
        read -r -p "按回车键返回主菜单..." _
        menu
    elif [[ "${installBBRStatus}" == "2" ]]; then
        local bbrTmpScript
        local bbrCommit="df15bd83fc75e28e31b194df879c091960053637"
        local bbrExpectedSha256="3d0754d1f867d4b080a302f33d67d0786c1b7862d4ac44b3dfc68f48e7531f8f"
        bbrTmpScript=$(mktemp /tmp/tcpx.XXXXXX.sh) || {
            echoContent red " ---> 创建临时脚本失败"
            read -r -p "按回车键返回主菜单..." _
            menu
            return 0
        }
        if ! wget -q -O "${bbrTmpScript}" "https://raw.githubusercontent.com/ylx2016/Linux-NetSpeed/${bbrCommit}/tcpx.sh" || [[ ! -s "${bbrTmpScript}" ]]; then
            rm -f "${bbrTmpScript}"
            echoContent red " ---> 下载脚本失败，已终止执行"
            read -r -p "按回车键返回主菜单..." _
            menu
            return 0
        fi
        local actualSha256=""
        actualSha256=$(sha256sum "${bbrTmpScript}" 2>/dev/null | awk '{print $1}')
        if [[ "${actualSha256}" != "${bbrExpectedSha256}" ]]; then
            rm -f "${bbrTmpScript}"
            echoContent red " ---> 脚本 SHA256 校验未通过 (${actualSha256:-未知})，已拒绝执行"
            read -r -p "按回车键返回主菜单..." _
            menu
            return 0
        fi
        if ! bash -n "${bbrTmpScript}"; then
            rm -f "${bbrTmpScript}"
            echoContent red " ---> 脚本语法校验未通过，已拒绝执行"
            read -r -p "按回车键返回主菜单..." _
            menu
            return 0
        fi
        chmod +x "${bbrTmpScript}" && bash "${bbrTmpScript}"
        rm -f "${bbrTmpScript}"
        read -r -p "按回车键返回主菜单..." _
        menu
    elif [[ "${installBBRStatus}" == "0" || -z "${installBBRStatus}" ]]; then
        menu
    else
        echoContent red " ---> 输入无效，请输入 0-2"
        bbrInstall
    fi
}

# 查看、检查日志
checkLog() {
    if [[ "${coreInstallType}" == "2" ]]; then
        echoContent red "\n ---> 此功能仅支持Xray-core内核"
        read -r -p "按回车键返回核心服务管理..." _
        coreVersionManageMenu 1
        return 0
    fi
    if [[ -z "${configPath}" && -z "${realityStatus}" ]]; then
        echoContent red " ---> 没有检测到安装目录，请执行脚本安装内容"
        read -r -p "按回车键返回核心服务管理..." _
        coreVersionManageMenu 1
        return 0
    fi
    local realityLogShow=
    local logStatus=false
    if grep -q "access" "${configPath}00_log.json" 2>/dev/null; then
        logStatus=true
    fi

    echoContent skyBlue "\n功能 $1/${totalProgress} : 查看日志"
    echoContent red "\n=============================================================="
    echoContent yellow "# 建议仅调试时打开access日志\n"

    if [[ "${logStatus}" == "false" ]]; then
        echoContent yellow "1.打开access日志"
    else
        echoContent yellow "1.关闭access日志"
    fi

    echoContent yellow "2.监听access日志"
    echoContent yellow "3.监听error日志"
    echoContent yellow "4.查看证书定时任务日志"
    echoContent yellow "5.查看证书安装日志"
    echoContent yellow "6.清空日志"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "0.返回 Xray-core 管理"
    echoContent red "=============================================================="

    read -r -p "请选择 [0-6]: " selectAccessLogType
    local configPathLog=${configPath//conf\//}

    case ${selectAccessLogType} in
    0 | "")
        xrayVersionManageMenu 1
        return 0
        ;;
    1)
        if [[ "${logStatus}" == "false" ]]; then
            realityLogShow=true
            cat <<EOF >${configPath}00_log.json
{
  "log": {
  	"access":"${configPathLog}access.log",
    "error": "${configPathLog}error.log",
    "loglevel": "debug"
  }
}
EOF
        elif [[ "${logStatus}" == "true" ]]; then
            realityLogShow=false
            cat <<EOF >${configPath}00_log.json
{
  "log": {
    "error": "${configPathLog}error.log",
    "loglevel": "warning"
  }
}
EOF
        fi

        if [[ ${realityStatus} == "7" ]]; then
            jqUpdateJsonFile "${configPath}07_VLESS_vision_reality_inbounds.json" --argjson show "${realityLogShow}" '.inbounds[1].streamSettings.realitySettings.show = $show' || return 1
        fi
        if [[ ${realityStatus} == "12" ]]; then
            jqUpdateJsonFile "${configPath}12_VLESS_XHTTP_inbounds.json" --argjson show "${realityLogShow}" '.inbounds[0].streamSettings.realitySettings.show = $show' || return 1
        fi
        reloadCore
        checkLog 1
        ;;
    2)
        tail -f "${configPathLog}access.log"
        ;;
    3)
        tail -f "${configPathLog}error.log"
        ;;
    4)
        if [[ ! -f "/etc/v2ray-agent/crontab_tls.log" ]]; then
            touch /etc/v2ray-agent/crontab_tls.log
        fi
        tail -n 100 /etc/v2ray-agent/crontab_tls.log
        read -r -p "按回车键返回日志菜单..." _
        checkLog 1
        ;;
    5)
        tail -n 100 /etc/v2ray-agent/tls/acme.log
        read -r -p "按回车键返回日志菜单..." _
        checkLog 1
        ;;
    6)
        echo >"${configPathLog}access.log"
        echo >"${configPathLog}error.log"
        echoContent green " ---> 日志已清空"
        read -r -p "按回车键返回日志菜单..." _
        checkLog 1
        ;;
    *)
        echoContent red " ---> 输入无效，请输入 0-6"
        checkLog 1
        ;;
    esac
}

# 脚本快捷方式
aliasInstall() {
    local vasmaType=
    if [[ -f "$HOME/install.sh" ]] && [[ -d "/etc/v2ray-agent" ]] && grep -q "v2ray-agent" "$HOME/install.sh"; then
        mv -f "$HOME/install.sh" /etc/v2ray-agent/install.sh
        chmod 700 /etc/v2ray-agent/install.sh
        vasmaType=true
    fi
    if [[ -f "/etc/v2ray-agent/install.sh" ]]; then
        chmod 700 /etc/v2ray-agent/install.sh 2>/dev/null || true
        if [[ -d "/usr/bin/" ]]; then
            if [[ ! -L "/usr/bin/vasma" ]]; then
                ln -sf /etc/v2ray-agent/install.sh /usr/bin/vasma
                chmod 700 /usr/bin/vasma 2>/dev/null || true
            fi
        elif [[ -d "/usr/sbin" ]]; then
            if [[ ! -L "/usr/sbin/vasma" ]]; then
                ln -sf /etc/v2ray-agent/install.sh /usr/sbin/vasma
                chmod 700 /usr/sbin/vasma 2>/dev/null || true
            fi
        fi
        if [[ "${vasmaType}" == "true" ]]; then
            echoContent green "快捷方式创建成功，可执行 [vasma] 重新打开脚本"
        fi
    fi
}

# 检查ipv6、ipv4
checkIPv6() {
    currentIPv6IP=$(curl -s -6 -m 4 http://www.cloudflare.com/cdn-cgi/trace | grep "ip" | cut -d "=" -f 2)

    if [[ -z "${currentIPv6IP}" ]]; then
        echoContent red " ---> 不支持ipv6"
        return 1
    fi
}

# ipv6 分流
ipv6Routing() {
    if [[ -z "${configPath}" ]]; then
        echoContent red " ---> 未安装，请使用脚本安装"
        read -r -p "按回车键返回主菜单..." _
        menu
        return 0
    fi

    if ! checkIPv6; then
        read -r -p "按回车键返回智能分流菜单..." _
        routingToolsMenu 1
        return 0
    fi
    echoContent skyBlue "\n功能 1/${totalProgress} : IPv6分流"
    echoContent red "\n=============================================================="
    echoContent yellow "1.查看已分流域名"
    echoContent yellow "2.添加域名"
    echoContent yellow "3.设置IPv6全局"
    echoContent yellow "4.卸载IPv6分流"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "0.返回智能分流菜单"
    echoContent red "=============================================================="
    read -r -p "请选择 [0-4]: " ipv6Status
    if [[ "${ipv6Status}" == "0" || -z "${ipv6Status}" ]]; then
        routingToolsMenu 1
        return 0
    elif [[ "${ipv6Status}" == "1" ]]; then
        showIPv6Routing
        read -r -p "按回车键返回 IPv6 分流菜单..." _
        ipv6Routing 1
        return 0
    elif [[ "${ipv6Status}" == "2" ]]; then
        echoContent red "=============================================================="
        echoContent yellow "# 注意事项\n"
        echoContent yellow "# 注意事项"
        echoContent yellow "# 使用教程：https://www.v2ray-agent.com/archives/1683226921000 \n"

        read -r -p "请按照上面示例录入域名 (留空取消):" domainList
        if [[ -z "${domainList}" ]]; then
            ipv6Routing 1
            return 0
        fi
        if [[ "${coreInstallType}" == "1" ]]; then
            addXrayRouting IPv6_out outboundTag "${domainList}" "top"
            addXrayOutbound IPv6_out
        fi

        if [[ -n "${singBoxConfigPath}" ]]; then
            addSingBoxRouteRule "IPv6_out" "${domainList}" "IPv6_route"
            addSingBoxOutbound 01_direct_outbound
            addSingBoxOutbound IPv6_out
            addSingBoxOutbound IPv4_out
        fi

        echoContent green " ---> 添加完毕"

    elif [[ "${ipv6Status}" == "3" ]]; then

        echoContent red "=============================================================="
        echoContent yellow "# 注意事项\n"
        echoContent yellow "1.全局激活期间会优先于已有分流与黑名单规则（WARP/黑名单/白名单原规则保留，取消后自动恢复）"
        echoContent yellow "2.注意：菜单 4 为卸载整个 IPv6 分流（含原 IPv6 域名规则）；仅部分域名走 IPv6 请选菜单 2\n"
        read -r -p "是否确认设置？[y/n]:" IPv6OutStatus

        if [[ "${IPv6OutStatus}" == "y" ]]; then
            if [[ "${coreInstallType}" == "1" ]]; then
                addXrayOutbound IPv6_out
                if [[ ! -f "${configPath}09_routing.json" ]]; then
                    cat <<EOF >"${configPath}09_routing.json"
{
  "routing": {
    "type": "field",
    "rules": []
  }
}
EOF
                fi
                jqUpdateJsonFile "${configPath}09_routing.json" '
                  .routing.type = (.routing.type // "field") |
                  .routing.rules = (
                    [{"type":"field","network":"tcp,udp","outboundTag":"IPv6_out"}] +
                    [ (.routing.rules // [])[] | select(((.domain == null) and (.ip == null) and (.inboundTag == null) and (.protocol == null) and (.port == null) and (.source == null) and (.user == null) and (.attrs == null)) | not) ]
                  )' || return 1
                ensureXrayBaseRoutingRules "${configPath}09_routing.json" || return 1
            fi
            if [[ -n "${singBoxConfigPath}" ]]; then
                removeSingBoxConfig "00_0_warp_IPv4_global_route"
                removeSingBoxConfig "00_0_warp_IPv6_global_route"
                addSingBoxOutbound IPv6_out
                cat <<EOF >"${singBoxConfigPath}00_0_ipv6_global_route.json"
{
  "route": {
    "rules": [
      {
        "inbound": [
          "socks5_inbound"
        ],
        "invert": true,
        "action": "route",
        "outbound": "IPv6_out"
      }
    ]
  }
}
EOF
            fi

            echoContent green " ---> IPv6全局出站设置完毕"
        else

            echoContent green " ---> 放弃设置"
            ipv6Routing 1
            return 0
        fi

    elif [[ "${ipv6Status}" == "4" ]]; then
        if [[ "${coreInstallType}" == "1" ]]; then
            unInstallRouting IPv6_out outboundTag

            removeXrayOutbound IPv6_out
            addXrayOutbound "z_direct_outbound"
            ensureXrayBaseRoutingRules "${configPath}09_routing.json" || return 1
        fi

        if [[ -n "${singBoxConfigPath}" ]]; then
            removeSingBoxConfig "00_0_ipv6_global_route"
            removeSingBoxConfig IPv6_out
            removeSingBoxConfig "IPv6_route"
            addSingBoxOutbound "01_direct_outbound"
        fi

        echoContent green " ---> IPv6分流卸载成功"
    else
        echoContent red " ---> 选择错误，请输入 0-4"
        ipv6Routing 1
        return 0
    fi

    reloadCore
    read -r -p "按回车键返回智能分流菜单..." _
    routingToolsMenu 1
}

# ipv6分流规则展示
showIPv6Routing() {
    if [[ "${coreInstallType}" == "1" ]]; then
        if [[ -f "${configPath}09_routing.json" ]]; then
            echoContent yellow "Xray-core："
            if jq -e '.routing.rules[]? | select(.outboundTag == "IPv6_out" and (.domain == null) and (.ip == null) and (.network == "tcp,udp"))' "${configPath}09_routing.json" >/dev/null 2>&1; then
                echoContent green " ---> 已设置IPv6全局分流"
            else
                jq -r -c '.routing.rules[]|select (.outboundTag=="IPv6_out")|.domain' ${configPath}09_routing.json | jq -r
            fi
        elif [[ ! -f "${configPath}09_routing.json" && -f "${configPath}IPv6_out.json" ]]; then
            echoContent yellow "Xray-core"
            echoContent green " ---> 已设置IPv6全局分流"
        else
            echoContent yellow " ---> 未安装IPv6分流"
        fi

    fi
    if [[ -n "${singBoxConfigPath}" ]]; then
        if [[ -f "${singBoxConfigPath}00_0_ipv6_global_route.json" ]]; then
            echoContent yellow "sing-box"
            echoContent green " ---> 已设置IPv6全局分流"
        elif [[ -f "${singBoxConfigPath}IPv6_route.json" ]]; then
            echoContent yellow "sing-box"
            jq -r -c '.route.rules[]|select (.outbound=="IPv6_out")' "${singBoxConfigPath}IPv6_route.json" | jq -r
        elif [[ ! -f "${singBoxConfigPath}IPv6_route.json" && -f "${singBoxConfigPath}IPv6_out.json" ]]; then
            echoContent yellow "sing-box"
            echoContent green " ---> 已设置IPv6全局分流"
        else
            echoContent yellow " ---> 未安装IPv6分流"
        fi
    fi
}
# bt下载管理
btTools() {
    if [[ "${coreInstallType}" == "2" ]]; then
        echoContent red "\n ---> 此功能仅支持Xray-core内核，请等待后续更新"
        read -r -p "按回车键返回站点与证书管理..." _
        siteCertMenu
        return 0
    fi
    if [[ -z "${configPath}" ]]; then
        echoContent red " ---> 未安装，请使用脚本安装"
        read -r -p "按回车键返回站点与证书管理..." _
        siteCertMenu
        return 0
    fi

    echoContent skyBlue "\n功能 1/${totalProgress} : bt下载管理"
    echoContent red "\n=============================================================="

    if [[ -f ${configPath}09_routing.json ]] && grep -q bittorrent <${configPath}09_routing.json; then
        echoContent yellow "当前状态:已禁止下载BT"
    else
        echoContent yellow "当前状态:允许下载BT"
    fi

    echoContent yellow "1.禁止下载BT"
    echoContent yellow "2.允许下载BT"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "0.返回站点与证书管理"
    echoContent red "=============================================================="
    read -r -p "请选择 [0-2]: " btStatus
    if [[ "${btStatus}" == "0" || -z "${btStatus}" ]]; then
        siteCertMenu
        return 0
    elif [[ "${btStatus}" == "1" ]]; then

        if [[ -f "${configPath}09_routing.json" ]]; then

            unInstallRouting blackhole_out outboundTag bittorrent

            jqUpdateJsonFile "${configPath}09_routing.json" '.routing.rules += [{"type":"field","outboundTag":"blackhole_out","protocol":["bittorrent"]}]' || return 1
            ensureXrayBaseRoutingRules "${configPath}09_routing.json" || return 1

        else
            cat <<EOF >${configPath}09_routing.json
{
    "routing":{
        "domainStrategy": "IPOnDemand",
        "rules": [
          {
            "type": "field",
            "outboundTag": "blackhole_out",
            "protocol": [ "bittorrent" ]
          }
        ]
  }
}
EOF
            ensureXrayBaseRoutingRules "${configPath}09_routing.json" || return 1
        fi

        installSniffing
        removeXrayOutbound blackhole_out
        addXrayOutbound blackhole_out

        echoContent green " ---> 禁止BT下载"

    elif [[ "${btStatus}" == "2" ]]; then

        unInstallSniffing

        unInstallRouting blackhole_out outboundTag bittorrent

        echoContent green " ---> 允许BT下载"
    else
        echoContent red " ---> 选择错误，请输入 0-2"
        btTools 1
        return 0
    fi

    reloadCore
    read -r -p "按回车键返回站点与证书管理..." _
    siteCertMenu
}

# 域名黑名单
blacklist() {
    if [[ -z "${configPath}" ]]; then
        echoContent red " ---> 未安装，请使用脚本安装"
        read -r -p "按回车键返回站点与证书管理..." _
        siteCertMenu
        return 0
    fi

    echoContent skyBlue "\n进度  $1/${totalProgress} : 域名黑名单"
    echoContent red "\n=============================================================="
    echoContent yellow "1.查看已屏蔽域名"
    echoContent yellow "2.添加域名"
    echoContent yellow "3.屏蔽大陆域名+IP"
    echoContent yellow "4.卸载黑/白名单"
    echoContent yellow "5.添加IP"
    echoContent yellow "6.添加域名白名单"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "0.返回站点与证书管理"
    echoContent red "=============================================================="

    read -r -p "请选择 [0-6]: " blacklistStatus
    if [[ "${blacklistStatus}" == "0" || -z "${blacklistStatus}" ]]; then
        siteCertMenu
        return 0
    elif [[ "${blacklistStatus}" == "1" ]]; then
        if [[ -f "${configPath}09_routing.json" ]]; then
            jq -r -c '.routing.rules[] | select(.outboundTag=="blackhole_out" and ((.ruleTag // "") | startswith("agent_guard_") | not) and (((.inboundTag // []) | any(test("^dokodemo-in"))) | not)) | .domain // empty' "${configPath}09_routing.json" | jq -r
        else
            echoContent yellow " ---> 暂无黑名单规则"
        fi
        read -r -p "按回车键返回黑名单管理..." _
        blacklist 1
        return 0
    elif [[ "${blacklistStatus}" == "2" ]]; then
        echoContent red "=============================================================="
        echoContent yellow "# 注意事项\n"
        echoContent yellow "1.规则支持预定义域名列表[https://github.com/v2fly/domain-list-community]"
        echoContent yellow "2.规则支持自定义域名"
        echoContent yellow "3.录入示例:speedtest,facebook,cn,example.com"
        echoContent yellow "4.如果域名在预定义域名列表中存在则使用 geosite:xx，如果不存在则默认使用输入的域名"
        echoContent yellow "5.添加规则为增量配置，不会删除之前设置的内容\n"
        read -r -p "请按照上面示例录入域名 (留空取消):" domainList
        if [[ -z "${domainList}" ]]; then
            blacklist 1
            return 0
        fi
        if [[ "${coreInstallType}" == "1" ]]; then
            addXrayRouting blackhole_out outboundTag "${domainList}"
            addXrayOutbound blackhole_out
        fi

        if [[ -n "${singBoxConfigPath}" ]]; then
            addSingBoxRouteRule "block_domain_outbound" "${domainList}" "block_domain_route"
            addSingBoxOutbound "block_domain_outbound"
            addSingBoxOutbound "01_direct_outbound"
        fi
        echoContent green " ---> 添加完毕"

    elif [[ "${blacklistStatus}" == "3" ]]; then
        local allowDomainList="googleplay.com,play.google.com,play.googleapis.com,play-lh.googleusercontent.com,play-games.googleusercontent.com,play-fe.googleapis.com,dl.google.com,apple.com,apple-pki,apple-tvplus,apple-update,itunes,icloud,beats,bing.com,microsoft.com,gstatic,xn--ngstr-lra8j.com,googleapis.com,googleapis.cn"

        if [[ "${coreInstallType}" == "1" ]]; then
            unInstallRouting blackhole_out outboundTag
            unInstallRouting blackhole_ip_out outboundTag

            addXrayRouting blackhole_out outboundTag "cn"
            addXrayIPRouting blackhole_ip_out outboundTag "cn"
            addXrayRouting allow_domain_direct_outbound outboundTag "${allowDomainList}" "top"

            addXrayOutbound blackhole_out
            addXrayOutbound blackhole_ip_out
            addXrayOutbound allow_domain_direct_outbound
        fi

        if [[ -n "${singBoxConfigPath}" ]]; then

            addSingBoxRouteRule "cn_block_outbound" "cn" "cn_block_route"
            addSingBoxGeoIPRouteRule "block_ip_outbound" "cn" "cn_block_ip_route"
            addSingBoxRouteRule "01_direct_outbound" "${allowDomainList}" "00_allow_domain_route"

            addSingBoxOutbound "cn_block_outbound"
            addSingBoxOutbound "block_ip_outbound"
            addSingBoxOutbound "01_direct_outbound"
        fi

        echoContent green " ---> 屏蔽大陆域名+IP完毕"

    elif [[ "${blacklistStatus}" == "4" ]]; then
        if [[ "${coreInstallType}" == "1" ]]; then
            unInstallRouting blackhole_out outboundTag
            unInstallRouting blackhole_ip_out outboundTag
            unInstallRouting allow_domain_direct_outbound outboundTag

            removeXrayOutbound blackhole_ip_out
            removeXrayOutbound allow_domain_direct_outbound
        fi

        if [[ -n "${singBoxConfigPath}" ]]; then
            removeSingBoxConfig "cn_block_route"
            removeSingBoxConfig "cn_block_outbound"
            removeSingBoxConfig "cn_block_ip_route"
            removeSingBoxConfig "block_ip_route"
            removeSingBoxConfig "block_ip_outbound"

            removeSingBoxConfig "cn_01_google_play_route"
            removeSingBoxConfig "00_allow_domain_route"

            removeSingBoxConfig "block_domain_route"
            removeSingBoxConfig "block_domain_outbound"
        fi
        echoContent green " ---> 域名黑名单/白名单删除完毕"
    elif [[ "${blacklistStatus}" == "5" ]]; then
        echoContent red "=============================================================="
        echoContent yellow "录入示例:1.1.1.1,8.8.8.8,1.1.1.0/24,2400:3200::/32\n"
        read -r -p "请按照上面示例录入IP:" ipList
        if [[ -z "${ipList}" ]]; then
            echoContent red " ---> IP不可为空"
            blacklist 1
            return 0
        fi

        if [[ "${coreInstallType}" == "1" ]]; then
            addXrayIPRouting blackhole_ip_out outboundTag "${ipList}"
            addXrayOutbound blackhole_ip_out
        fi

        if [[ -n "${singBoxConfigPath}" ]]; then
            addSingBoxIPRouteRule "block_ip_outbound" "${ipList}" "block_ip_route"
            addSingBoxOutbound "block_ip_outbound"
        fi
        echoContent green " ---> 添加IP完毕"
    elif [[ "${blacklistStatus}" == "6" ]]; then
        echoContent red "=============================================================="
        echoContent yellow "录入示例:speedtest,openai,google.com\n"
        read -r -p "请按照上面示例录入域名:" allowDomainList
        if [[ -z "${allowDomainList}" ]]; then
            echoContent red " ---> 域名不可为空"
            blacklist 1
            return 0
        fi

        if [[ "${coreInstallType}" == "1" ]]; then
            addXrayRouting allow_domain_direct_outbound outboundTag "${allowDomainList}" "top"
            addXrayOutbound allow_domain_direct_outbound
        fi

        if [[ -n "${singBoxConfigPath}" ]]; then
            addSingBoxRouteRule "01_direct_outbound" "${allowDomainList}" "00_allow_domain_route"
            addSingBoxOutbound "01_direct_outbound"
        fi
        echoContent green " ---> 添加域名白名单完毕"
    else
        echoContent red " ---> 选择错误，请输入 0-6"
        blacklist 1
        return 0
    fi
    reloadCore
    read -r -p "按回车键返回黑名单管理..." _
    blacklist 1
}
# 下载 dlc.dat_plain.yml 到核心目录
downloadDLCPlainYAML() {
    local corePath=$1
    local dlcFilePath="${corePath}/dlc.dat_plain.yml"
    local tmpFilePath="${dlcFilePath}.tmp"

    if [[ -z "${corePath}" ]]; then
        return 1
    fi

    mkdir -p "${corePath}" >/dev/null 2>&1
    if [[ -s "${dlcFilePath}" ]]; then
        return 0
    fi
    local dlcDownloadURL="https://github.com/v2fly/domain-list-community/releases/latest/download/dlc.dat_plain.yml"
    if [[ "${release}" == "alpine" ]]; then
        wget -c -O "${tmpFilePath}" "${dlcDownloadURL}" >/dev/null 2>&1
    else
        wget -c "${wgetShowProgressStatus}" -O "${tmpFilePath}" "${dlcDownloadURL}" >/dev/null 2>&1
    fi

    # shellcheck disable=SC2181
    if [[ "$?" -ne 0 || ! -s "${tmpFilePath}" ]]; then
        rm -f "${tmpFilePath}" >/dev/null 2>&1
        return 1
    fi

    mv "${tmpFilePath}" "${dlcFilePath}" >/dev/null 2>&1
}

# 转义grep/regex匹配字符
escapeDLCRegexPattern() {
    # shellcheck disable=SC2016
    # shellcheck disable=SC2001
    echo "$1" | sed -e 's/[.[\*^$()+?{|]/\\&/g'
}

# 根据规则行号向上回溯对应name
getDLCNameByRuleLine() {
    local ruleLine=$1
    local dlcFilePath=$2
    awk -v targetLine="${ruleLine}" '
    /^[[:space:]]*-[[:space:]]*name:[[:space:]]*/ {
        line = $0
        sub(/^[[:space:]]*-[[:space:]]*name:[[:space:]]*/, "", line)
        currentName = line
    }
    NR == targetLine {
        print currentName
        exit
    }' "${dlcFilePath}"
}

isDomainFormat() {
    local target=$1
    [[ "${target}" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z0-9-]{2,63}$ ]]
}

# 根据输入域名匹配 dlc.dat_plain.yml 对应 geosite name
getDLCGeositeName() {
    local inputRule=$1
    local corePath=$2
    local dlcFilePath="${corePath}/dlc.dat_plain.yml"

    if [[ -z "${inputRule}" || -z "${corePath}" ]]; then
        echo ""
        return
    fi

    local normalizedInput
    normalizedInput=$(echo "${inputRule}" | tr '[:upper:]' '[:lower:]' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    normalizedInput=${normalizedInput#domain:}
    normalizedInput=${normalizedInput#full:}
    normalizedInput=${normalizedInput#keyword:}

    if [[ -z "${normalizedInput}" ]]; then
        echo ""
        return
    fi

    if isDomainFormat "${normalizedInput}"; then
        return
    fi

    if ! downloadDLCPlainYAML "${corePath}"; then
        echo ""
        return
    fi

    local escapedInput=
    escapedInput=$(escapeDLCRegexPattern "${normalizedInput}")

    local matchedLine=
    matchedLine=$(grep -n -m1 -E "^[[:space:]]*-[[:space:]]*name:[[:space:]]*\"?${escapedInput}\"?[[:space:]]*$" "${dlcFilePath}")
    if [[ -n "${matchedLine}" ]]; then
        echo "${normalizedInput}"
    fi
}

# 获取规则匹配结果，优先geosite，失败回退domain
getDLCMatchedRuleValue() {
    local inputRule=$1
    local corePath=$2
    local normalizedInput=
    normalizedInput=$(echo "${inputRule}" | tr '[:upper:]' '[:lower:]' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')

    if isDomainFormat "${normalizedInput}"; then
        local escapedDomain=
        escapedDomain=$(escapeDLCRegexPattern "${normalizedInput}")
        echo "regexp:.*${escapedDomain}.*"
        return
    fi

    local matchedRuleName=
    matchedRuleName=$(getDLCGeositeName "${normalizedInput}" "${corePath}")
    if [[ -n "${matchedRuleName}" ]]; then
        echo "geosite:${matchedRuleName}"
    else
        echo "domain:${normalizedInput}"
    fi
}

# 统一确保 Xray 09_routing.json 中的基础入站分流规则与末尾兜底规则，同时保留用户前置分流顺序
ensureXrayBaseRoutingRules() {
    local routingFile=${1:-${configPath:-/etc/v2ray-agent/xray/conf/}09_routing.json}
    local xrayConfDir
    xrayConfDir=$(dirname "${routingFile}")/

    if [[ ! -f "${routingFile}" ]]; then
        cat <<EOF >"${routingFile}"
{
  "routing": {
    "type": "field",
    "rules": []
  }
}
EOF
    fi

    local hasReality=false realitySni="" hasXhttpTls=false
    if [[ -f "${xrayConfDir}07_VLESS_vision_reality_inbounds.json" ]]; then
        hasReality=true
        realitySni=$(jq -r '.inbounds[]? | select(.streamSettings.realitySettings) | .streamSettings.realitySettings.serverNames[0] // empty' "${xrayConfDir}07_VLESS_vision_reality_inbounds.json" 2>/dev/null | head -1)
    fi
    if [[ -f "${xrayConfDir}14_VLESS_XHTTP_TLS_inbounds.json" ]]; then
        hasXhttpTls=true
    fi

    local catchallTag="z_direct_outbound" isGlobalOverride=false
    if jq -e '.routing.rules[]? | select(.outboundTag == "IPv6_out" and (.domain == null) and (.ip == null) and (.inboundTag == null) and (.protocol == null) and (.port == null) and (.source == null) and (.user == null) and (.attrs == null))' "${routingFile}" >/dev/null 2>&1; then
        catchallTag="IPv6_out"
        isGlobalOverride=true
    elif jq -e '.routing.rules[]? | select((.outboundTag // "" | test("^wireguard_out_IPv[46]$")) and (.domain == null) and (.ip == null) and (.inboundTag == null) and (.protocol == null) and (.port == null) and (.source == null) and (.user == null) and (.attrs == null))' "${routingFile}" >/dev/null 2>&1; then
        catchallTag=$(jq -r '.routing.rules[]? | select((.outboundTag // "" | test("^wireguard_out_IPv[46]$")) and (.domain == null) and (.ip == null) and (.inboundTag == null) and (.protocol == null) and (.port == null) and (.source == null) and (.user == null) and (.attrs == null)) | .outboundTag' "${routingFile}" 2>/dev/null | head -1)
        isGlobalOverride=true
    fi

    local guardDirectTag="z_direct_outbound"
    if [[ "${catchallTag}" == "IPv6_out" && ! -f "${xrayConfDir}z_direct_outbound.json" ]]; then
        guardDirectTag="IPv6_out"
    fi

    local guardRules='[]'
    if [[ "${hasReality}" == "true" ]]; then
        if [[ -n "${realitySni}" ]]; then
            guardRules=$(jq -n --arg sni "${realitySni}" --arg direct "${guardDirectTag}" '[
              {"type":"field","inboundTag":["dokodemo-in-VLESSReality"],"domain":[$sni],"outboundTag":$direct},
              {"type":"field","inboundTag":["dokodemo-in-VLESSReality"],"outboundTag":"blackhole_out"}
            ]')
        else
            guardRules='[{"type":"field","inboundTag":["dokodemo-in-VLESSReality"],"outboundTag":"blackhole_out"}]'
        fi
        if [[ "${xrayConfDir}" == "/etc/v2ray-agent/xray/conf/" && ! -f "${xrayConfDir}blackhole_out.json" ]]; then
            addXrayOutbound blackhole_out >/dev/null 2>&1 || true
        fi
    fi
    if [[ "${hasXhttpTls}" == "true" ]]; then
        guardRules=$(echo "${guardRules}" | jq --arg direct "${guardDirectTag}" '. + [{"type":"field","inboundTag":["dokodemo-in-VLESSXHTTPTLS"],"outboundTag":$direct}]')
    fi

    if [[ "${catchallTag}" == "z_direct_outbound" && "${xrayConfDir}" == "/etc/v2ray-agent/xray/conf/" && ! -f "${xrayConfDir}z_direct_outbound.json" ]]; then
        addXrayOutbound z_direct_outbound >/dev/null 2>&1 || true
    fi

    jqUpdateJsonFile "${routingFile}" --argjson guards "${guardRules}" --arg catchall "${catchallTag}" --argjson isGlobal "${isGlobalOverride}" '
      .routing.type = (.routing.type // "field") |
      .routing.rules = (
        $guards +
        (if $isGlobal then [{"type":"field","network":"tcp,udp","outboundTag":$catchall}] else [] end) +
        [ (.routing.rules // [])[] |
          select(
            (((.inboundTag // []) | any(test("^dokodemo-in"))) | not) and
            (((.domain == null) and (.ip == null) and (.inboundTag == null) and (.protocol == null) and (.port == null) and (.source == null) and (.user == null) and (.attrs == null)) | not)
          )
        ] +
        (if $isGlobal then [] else [{"type":"field","network":"tcp,udp","outboundTag":$catchall}] end)
      )' || return 1
}

# 添加routing配置
addXrayRouting() {

    local tag=$1    # warp-socks
    local type=$2   # outboundTag/inboundTag
    local domain=$3 # 域名
    local rulePosition=$4
    local writeMode=${5:-append}

    if [[ -z "${tag}" || -z "${type}" || -z "${domain}" ]]; then
        echoContent red " ---> 参数错误"
        return 1
    fi

    local routingRule=
    if [[ ! -f "${configPath}09_routing.json" ]]; then
        cat <<EOF >${configPath}09_routing.json
{
    "routing":{
        "type": "field",
        "rules": [
            {
                "type": "field",
                "domain": [
                ],
            "outboundTag": "${tag}"
          }
        ]
  }
}
EOF
    fi
    local routingRule=
    if [[ "${writeMode}" != "overwrite" ]]; then
        routingRule=$(jq -r ".routing.rules[]|select(.outboundTag==\"${tag}\" and (.protocol == null) and (.inboundTag == null) and (.ip == null) and (.network == null) and ((.ruleTag // \"\" | startswith(\"agent_\")) | not))" ${configPath}09_routing.json)
    fi

    if [[ -z "${routingRule}" ]]; then
        routingRule="{\"type\": \"field\",\"domain\": [],\"outboundTag\": \"${tag}\"}"
    fi

    while read -r line; do
        line=$(echo "${line}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        [[ -z "${line}" ]] && continue
        local matchedRuleValue
        matchedRuleValue=$(getDLCMatchedRuleValue "${line}" "/etc/v2ray-agent/xray")
        if echo "${routingRule}" | jq -e --arg rule "${matchedRuleValue}" '(.domain // []) | index($rule) != null' >/dev/null; then
            echoContent yellow " ---> ${line}已存在，跳过"
        else
            routingRule=$(echo "${routingRule}" | jq -r --arg rule "${matchedRuleValue}" '.domain += [$rule]')
        fi
    done < <(echo "${domain}" | tr ',' '\n')

    unInstallRouting "${tag}" "${type}"
    if ! grep -q "gstatic.com" ${configPath}09_routing.json && [[ "${tag}" == "blackhole_out" ]]; then
        jqUpdateJsonFile "${configPath}09_routing.json" '.routing.rules += [{"type":"field","domain":["domain:gstatic.com"],"outboundTag":"allow_domain_direct_outbound"}]' || return 1
        addXrayOutbound allow_domain_direct_outbound
    fi

    if [[ "${rulePosition}" == "top" ]]; then
        jqUpdateJsonFile "${configPath}09_routing.json" --argjson rule "${routingRule}" '.routing.rules = [$rule] + .routing.rules' || return 1
    else
        jqUpdateJsonFile "${configPath}09_routing.json" --argjson rule "${routingRule}" '.routing.rules += [$rule]' || return 1
    fi
    ensureXrayBaseRoutingRules "${configPath}09_routing.json" || return 1
}

# 添加 Xray IP 屏蔽路由规则
# 支持 geoip:cn 与自定义 IPv4/IPv6/CIDR
addXrayIPRouting() {

    local tag=$1
    local type=$2
    local ipList=$3

    if [[ -z "${tag}" || -z "${type}" || -z "${ipList}" ]]; then
        echoContent red " ---> 参数错误"
        return 1
    fi

    if [[ ! -f "${configPath}09_routing.json" ]]; then
        cat <<EOF >${configPath}09_routing.json
{
    "routing":{
        "type": "field",
        "rules": []
    }
}
EOF
    fi

    local routingRule=
    routingRule=$(jq -r ".routing.rules[]|select(.outboundTag==\"${tag}\" and (.protocol == null) and (.ip != null))" ${configPath}09_routing.json)
    if [[ -z "${routingRule}" ]]; then
        routingRule="{\"type\": \"field\",\"ip\": [],\"outboundTag\": \"${tag}\"}"
    fi

    while read -r line; do
        line=$(echo "${line}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        if [[ -z "${line}" ]]; then
            continue
        fi

        local ipRuleValue=${line}
        if [[ "${line}" == "cn" ]]; then
            ipRuleValue="geoip:cn"
        fi

        if echo "${routingRule}" | jq -e --arg ip "${ipRuleValue}" '(.ip // []) | index($ip) != null' >/dev/null; then
            echoContent yellow " ---> ${ipRuleValue}已存在，跳过"
        else
            routingRule=$(echo "${routingRule}" | jq -r --arg ip "${ipRuleValue}" '.ip += [$ip]')
        fi
    done < <(echo "${ipList}" | tr ',' '\n')

    unInstallRouting "${tag}" "${type}"
    jqUpdateJsonFile "${configPath}09_routing.json" --argjson rule "${routingRule}" '.routing.rules += [$rule]' || return 1
    ensureXrayBaseRoutingRules "${configPath}09_routing.json" || return 1
}

# 添加 sing-box IP 屏蔽路由规则
# 支持增量合并历史 ip_cidr
addSingBoxIPRouteRule() {
    local outboundTag=$1
    local ipList=$2
    local routingName=$3

    local historyIPs=
    if [[ -f "${singBoxConfigPath}${routingName}.json" ]]; then
        historyIPs=$(jq -r '.route.rules[0].ip_cidr[]?' "${singBoxConfigPath}${routingName}.json" | paste -sd ',')
    fi

    if [[ -n "${historyIPs}" ]]; then
        ipList="${ipList},${historyIPs}"
    fi

    local ipCIDR=[]
    ipCIDR=$(echo "${ipList}" | tr ',' '\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | grep -v '^$' | sort -n | uniq | jq -R . | jq -s .)

    local ruleActionBlock=""
    if echo "${outboundTag}" | grep -q "block"; then
        ruleActionBlock="\"action\": \"reject\""
    else
        ruleActionBlock="\"action\": \"route\", \"outbound\": \"${outboundTag}\""
    fi

    cat <<EOF >"${singBoxConfigPath}${routingName}.json"
{
  "route": {
    "rules": [
      {
        "ip_cidr": ${ipCIDR},
        ${ruleActionBlock}
      }
    ]
  }
}
EOF
}

# 添加 sing-box GeoIP 远程规则
# 用于大陆 IP 自动屏蔽场景
addSingBoxGeoIPRouteRule() {
    local outboundTag=$1
    local geoipCode=$2
    local routingName=$3

    local ruleActionBlock=""
    if echo "${outboundTag}" | grep -q "block"; then
        ruleActionBlock="\"action\": \"reject\""
    else
        ruleActionBlock="\"action\": \"route\", \"outbound\": \"${outboundTag}\""
    fi

    cat <<EOF >"${singBoxConfigPath}${routingName}.json"
{
  "route": {
    "rules": [
      {
        "rule_set": [
          "geoip_${geoipCode}_${routingName}"
        ],
        ${ruleActionBlock}
      }
    ],
    "rule_set": [
      {
        "tag": "geoip_${geoipCode}_${routingName}",
        "type": "remote",
        "format": "binary",
        "url": "https://raw.githubusercontent.com/SagerNet/sing-geoip/rule-set/geoip-${geoipCode}.srs",
        "http_client": "rule_set_http"
      }
    ]
  }
}
EOF
}
# 根据tag卸载Routing
unInstallRouting() {
    local tag=$1
    local type=$2
    local protocol=$3

    if [[ -f "${configPath}09_routing.json" ]]; then
        if [[ -n "${protocol}" ]]; then
            jqUpdateJsonFile "${configPath}09_routing.json" --arg type "${type}" --arg tag "${tag}" --arg proto "${protocol}" 'del(.routing.rules[] | select(.[$type] == $tag and (.protocol | index($proto))))' || return 1
        else
            jqUpdateJsonFile "${configPath}09_routing.json" --arg type "${type}" --arg tag "${tag}" 'del(.routing.rules[] | select(.[$type] == $tag and (.protocol == null) and ((.ruleTag // "" | startswith("agent_")) | not) and (((.inboundTag // []) | any(test("^dokodemo-in"))) | not)))' || return 1
        fi
    fi
}

# 卸载嗅探
unInstallSniffing() {
    local inbound
    while IFS= read -r -d '' inbound; do
        if grep -q "destOverride" "${inbound}"; then
            jqUpdateJsonFile "${inbound}" '.inbounds |= map(if .tag=="dokodemo-in-VLESSReality" then . else del(.sniffing) end)' || return 1
        fi
    done < <(find "${configPath}" -name "*inbounds.json*" -print0)
}

# 安装嗅探
installSniffing() {
    readInstallType
    if [[ "${coreInstallType}" == "1" ]]; then
        if [[ -f "${configPath}02_VLESS_TCP_inbounds.json" ]]; then
            if ! grep -q "destOverride" <"${configPath}02_VLESS_TCP_inbounds.json"; then
                jqUpdateJsonFile "${configPath}02_VLESS_TCP_inbounds.json" '.inbounds[0].sniffing = {"enabled":true,"destOverride":["http","tls","quic"]}' || return 1
            fi
        fi
    fi
}

# 读取第三方warp配置
readConfigWarpReg() {
    if [[ ! -s "/etc/v2ray-agent/warp/config" ]]; then
        local tmpConfig
        tmpConfig=$(mktemp /etc/v2ray-agent/warp/config.XXXXXX) || return 1
        if /etc/v2ray-agent/warp/warp-reg >"${tmpConfig}" && grep -q private_key "${tmpConfig}"; then
            mv -f "${tmpConfig}" /etc/v2ray-agent/warp/config || { rm -f "${tmpConfig}"; return 1; }
        else
            rm -f "${tmpConfig}"
            return 1
        fi
    fi

    secretKeyWarpReg=$(grep <"/etc/v2ray-agent/warp/config" private_key | awk '{print $2}')

    addressWarpReg=$(grep <"/etc/v2ray-agent/warp/config" v6 | awk '{print $2}')

    publicKeyWarpReg=$(grep <"/etc/v2ray-agent/warp/config" public_key | awk '{print $2}')

    reservedWarpReg=$(grep <"/etc/v2ray-agent/warp/config" reserved | awk -F "[:]" '{print $2}')

}
# 安装warp-reg工具
installWarpReg() {
    if [[ ! -f "/etc/v2ray-agent/warp/warp-reg" ]]; then
        echo
        echoContent yellow "# 注意事项"
        echoContent yellow "# 依赖第三方程序，请熟知其中风险"
        echoContent yellow "# 项目地址：https://github.com/badafans/warp-reg \n"

        read -r -p "warp-reg未安装，是否安装 ？[y/n]:" installWarpRegStatus

        if [[ "${installWarpRegStatus}" == "y" ]]; then

            curl -fsSLo /etc/v2ray-agent/warp/warp-reg "https://github.com/badafans/warp-reg/releases/download/v1.0/${warpRegCoreCPUVendor}" || { rm -f /etc/v2ray-agent/warp/warp-reg; return 1; }
            chmod 755 /etc/v2ray-agent/warp/warp-reg

        else
            echoContent yellow " ---> 放弃安装"
            return 1
        fi
    fi
}

# 实时探测 WARP 隧道连通性与真实出口 IP（临时 loopback SOCKS5 探针，不扰动现网服务与路由表）
probeWarpExitIP() {
    local type=$1
    local coreKind=$2
    local testPort="" candidate
    for ((candidate = 38100; candidate <= 38120; candidate++)); do
        if command -v ss >/dev/null 2>&1; then
            if ! ss -tln 2>/dev/null | grep -qE "[:.]${candidate}([[:space:]]|$)"; then
                testPort=${candidate}
                break
            fi
        elif command -v lsof >/dev/null 2>&1; then
            if ! lsof -iTCP:"${candidate}" -sTCP:LISTEN >/dev/null 2>&1; then
                testPort=${candidate}
                break
            fi
        else
            testPort=${candidate}
            break
        fi
    done
    if [[ -z "${testPort}" ]]; then
        echoContent red "   [${coreKind} 实测] 未找到可用回环测试端口"
        return 1
    fi

    local tmpDir probePid=""
    tmpDir=$(mktemp -d /tmp/v2ray-agent-warp-probe.XXXXXX) || {
        echoContent red "   [${coreKind} 实测] 创建临时目录失败"
        return 1
    }
    trap 'kill "${probePid:-}" >/dev/null 2>&1 || true; rm -rf "${tmpDir:-}"' INT TERM

    local binPath="" strat="ipv4_only"
    [[ "${type}" == "IPv6" ]] && strat="ipv6_only"

    if [[ "${coreKind}" == "xray" ]]; then
        binPath="/etc/v2ray-agent/xray/xray"
        local wgFile="${configPath}wireguard_out_${type}.json"
        if [[ ! -x "${binPath}" || ! -f "${wgFile}" ]]; then
            trap - INT TERM
            rm -rf "${tmpDir}"
            echoContent yellow "   [Xray 实测] 跳过（未找到核心或 ${wgFile}）"
            return 0
        fi
        if ! jq -n --argjson port "${testPort}" --slurpfile wg "${wgFile}" '
          {
            log: {loglevel: "none"},
            inbounds: [{listen: "127.0.0.1", port: $port, protocol: "socks", settings: {auth: "noauth"}}],
            outbounds: [ ($wg[0].outbounds[0] | .settings.noKernelTun = true) ]
          }' >"${tmpDir}/probe.json"; then
            trap - INT TERM
            rm -rf "${tmpDir}"
            echoContent red "   [Xray 实测] 构建临时探测配置失败"
            return 1
        fi
    elif [[ "${coreKind}" == "sing-box" ]]; then
        binPath="/etc/v2ray-agent/sing-box/sing-box"
        local epFile="${singBoxConfigPath}wireguard_endpoints_${type}.json"
        if [[ ! -x "${binPath}" || ! -f "${epFile}" ]]; then
            trap - INT TERM
            rm -rf "${tmpDir}"
            echoContent yellow "   [sing-box 实测] 跳过（未找到核心或 ${epFile}）"
            return 0
        fi
        if ! jq -n --argjson port "${testPort}" --arg wgTag "wireguard_endpoints_${type}" --arg strat "${strat}" --slurpfile ep "${epFile}" '
          {
            log: {disabled: true},
            dns: {servers: [{tag: "local", type: "local"}]},
            inbounds: [{type: "socks", tag: "socks-probe", listen: "127.0.0.1", listen_port: $port}],
            endpoints: $ep[0].endpoints,
            route: {final: $wgTag, rules: [{action: "resolve", strategy: $strat}]}
          }' >"${tmpDir}/probe.json"; then
            trap - INT TERM
            rm -rf "${tmpDir}"
            echoContent red "   [sing-box 实测] 构建临时探测配置失败"
            return 1
        fi
    else
        trap - INT TERM
        rm -rf "${tmpDir}"
        return 1
    fi

    "${binPath}" run -c "${tmpDir}/probe.json" >/dev/null 2>&1 &
    probePid=$!

    local i ready=false
    for ((i = 0; i < 10; i++)); do
        if ! kill -0 "${probePid}" 2>/dev/null; then
            break
        fi
        if command -v ss >/dev/null 2>&1; then
            if ss -tln 2>/dev/null | grep -qE "127\.0\.0\.1:${testPort}([[:space:]]|$)"; then
                ready=true
                break
            fi
        elif [[ ${i} -ge 3 ]]; then
            ready=true
            break
        fi
        sleep 0.3
    done

    local traceOut=""
    if [[ "${ready}" == "true" ]] && kill -0 "${probePid}" 2>/dev/null; then
        traceOut=$(curl -sS -m 10 --socks5-hostname "127.0.0.1:${testPort}" "https://www.cloudflare.com/cdn-cgi/trace" 2>/dev/null || true)
    fi

    kill "${probePid}" >/dev/null 2>&1 || true
    wait "${probePid}" 2>/dev/null || true
    trap - INT TERM
    rm -rf "${tmpDir}"

    if [[ -z "${traceOut}" ]]; then
        echoContent red "   [${coreKind} 实测] 探测失败：WARP 隧道未能连通 Cloudflare（请检查 endpoint 连通性或目标地址族）"
        return 1
    fi

    local warpVal warpIp warpLoc warpColo
    warpVal=$(echo "${traceOut}" | awk -F= '/^warp=/{print $2}' | head -1)
    warpIp=$(echo "${traceOut}" | awk -F= '/^ip=/{print $2}' | head -1)
    warpLoc=$(echo "${traceOut}" | awk -F= '/^loc=/{print $2}' | head -1)
    warpColo=$(echo "${traceOut}" | awk -F= '/^colo=/{print $2}' | head -1)

    if [[ "${warpVal}" == "on" || "${warpVal}" == "plus" ]]; then
        echoContent green "   [${coreKind} 实测] 隧道状态: warp=${warpVal} | 出口 IP: ${warpIp:-未知} (地区: ${warpLoc:-未知}, 节点: ${warpColo:-未知})"
    else
        echoContent yellow "   [${coreKind} 实测] 隧道返回 warp=${warpVal:-未知} | 出口 IP: ${warpIp:-未知} (未确认走通 WARP)"
    fi
}

# 展示 WARP 运行状态、隧道出口 IP 与已分流域名
showWarpStatus() {
    local type=$1
    echoContent skyBlue "\n==================== WARP ${type} 分流状态诊断 ===================="

    local hostIPv4 hostIPv6
    hostIPv4=$(curl -4 -s -m 4 "https://www.cloudflare.com/cdn-cgi/trace" 2>/dev/null | awk -F= '/^ip=/{print $2}' | head -1)
    hostIPv6=$(curl -6 -s -m 4 "https://www.cloudflare.com/cdn-cgi/trace" 2>/dev/null | awk -F= '/^ip=/{print $2}' | head -1)
    echoContent white "  宿主机直连 IPv4 : ${hostIPv4:-无/不可达}"
    echoContent white "  宿主机直连 IPv6 : ${hostIPv6:-无/不可达}"

    if [[ -s "/etc/v2ray-agent/warp/config" ]]; then
        local wgAddr="172.16.0.2/32"
        [[ "${type}" == "IPv6" ]] && wgAddr="${addressWarpReg}/128"
        echoContent white "  WARP 隧道内网 IP : ${wgAddr} (凭证已就绪)"
    else
        echoContent yellow "  WARP 凭证状态   : 未找到 /etc/v2ray-agent/warp/config"
    fi

    if [[ "${coreInstallType}" == "1" ]]; then
        echoContent skyBlue "\n  [Xray-core 侧]"
        if [[ -f "${configPath}wireguard_out_${type}.json" ]]; then
            local xStrat xNoTun xMode="未配置路由规则"
            xStrat=$(jq -r '.outbounds[0].targetStrategy // "未设置"' "${configPath}wireguard_out_${type}.json" 2>/dev/null)
            xNoTun=$(jq -r 'if .outbounds[0].settings.noKernelTun == true then "true" else "false" end' "${configPath}wireguard_out_${type}.json" 2>/dev/null)
            if [[ -f "${configPath}09_routing.json" ]]; then
                if jq -e ".routing.rules[]? | select(.outboundTag==\"wireguard_out_${type}\" and (.domain == null) and (.ip == null) and (.network == \"tcp,udp\"))" "${configPath}09_routing.json" >/dev/null 2>&1; then
                    xMode="WARP 全局模式"
                else
                    local xDomCount
                    xDomCount=$(jq -r "[.routing.rules[]? | select(.outboundTag==\"wireguard_out_${type}\" and .domain != null) | .domain[]] | length" "${configPath}09_routing.json" 2>/dev/null)
                    if [[ -n "${xDomCount}" && "${xDomCount}" != "0" ]]; then
                        xMode="按域名分流 (${xDomCount} 条)"
                    fi
                fi
            fi
            echoContent green "   出站文件: wireguard_out_${type}.json | targetStrategy=${xStrat} | noKernelTun=${xNoTun}"
            echoContent green "   分流模式: ${xMode}"
            probeWarpExitIP "${type}" "xray"
        else
            echoContent yellow "   未安装 Xray wireguard_out_${type} 出站"
        fi
    fi

    if [[ -n "${singBoxConfigPath}" ]]; then
        echoContent skyBlue "\n  [sing-box 侧]"
        if [[ -f "${singBoxConfigPath}wireguard_endpoints_${type}.json" ]]; then
            local sbStrat sbMode="未配置路由规则"
            sbStrat=$(jq -r '.endpoints[0].domain_resolver.strategy // "未设置"' "${singBoxConfigPath}wireguard_endpoints_${type}.json" 2>/dev/null)
            if [[ -f "${singBoxConfigPath}00_0_warp_${type}_global_route.json" ]]; then
                sbMode="WARP 全局模式"
            elif [[ -f "${singBoxConfigPath}wireguard_endpoints_${type}_route.json" ]]; then
                sbMode="按域名分流"
            else
                sbMode="WARP 全局模式"
            fi
            echoContent green "   端点文件: wireguard_endpoints_${type}.json | strategy=${sbStrat}"
            echoContent green "   分流模式: ${sbMode}"
            probeWarpExitIP "${type}" "sing-box"
        else
            echoContent yellow "   未安装 sing-box wireguard_endpoints_${type} 端点"
        fi
    fi

    echoContent skyBlue "\n  [当前已配置域名列表]"
    showWireGuardDomain "${type}"
    echoContent red "=================================================================="
}

# 展示warp分流域名
showWireGuardDomain() {
    local type=$1
    # xray
    if [[ "${coreInstallType}" == "1" ]]; then
        if [[ -f "${configPath}09_routing.json" ]]; then
            echoContent yellow "Xray-core"
            if jq -e ".routing.rules[]? | select(.outboundTag==\"wireguard_out_${type}\" and (.domain == null) and (.ip == null) and (.network == \"tcp,udp\"))" "${configPath}09_routing.json" >/dev/null 2>&1; then
                echoContent green " ---> 已设置warp ${type}全局分流"
            else
                jq -r -c '.routing.rules[]|select (.outboundTag=="wireguard_out_'"${type}"'")|.domain' ${configPath}09_routing.json | jq -r
            fi
        elif [[ ! -f "${configPath}09_routing.json" && -f "${configPath}wireguard_out_${type}.json" ]]; then
            echoContent yellow "Xray-core"
            echoContent green " ---> 已设置warp ${type}全局分流"
        else
            echoContent yellow " ---> 未安装warp ${type}分流"
        fi
    fi

    # sing-box
    if [[ -n "${singBoxConfigPath}" ]]; then
        if [[ -f "${singBoxConfigPath}00_0_warp_${type}_global_route.json" ]]; then
            echoContent yellow "sing-box"
            echoContent green " ---> 已设置warp ${type}全局分流"
        elif [[ -f "${singBoxConfigPath}wireguard_endpoints_${type}_route.json" ]]; then
            echoContent yellow "sing-box"
            jq -r -c '.route.rules[]' "${singBoxConfigPath}wireguard_endpoints_${type}_route.json" | jq -r
        elif [[ ! -f "${singBoxConfigPath}wireguard_endpoints_${type}_route.json" && -f "${singBoxConfigPath}wireguard_endpoints_${type}.json" ]]; then
            echoContent yellow "sing-box"
            echoContent green " ---> 已设置warp ${type}全局分流"
        else
            echoContent yellow " ---> 未安装warp ${type}分流"
        fi
    fi

}

# 添加WireGuard分流
addWireGuardRoute() {
    local type=$1
    local tag=$2
    local domainList=$3
    local writeMode=${4:-append}
    # xray
    if [[ "${coreInstallType}" == "1" ]]; then

        addXrayRouting "wireguard_out_${type}" "${tag}" "${domainList}" "top" "${writeMode}"
        addXrayOutbound "wireguard_out_${type}"
    fi
    # sing-box
    if [[ -n "${singBoxConfigPath}" ]]; then
        removeSingBoxConfig "00_0_warp_${type}_global_route"

        # rule
        addSingBoxRouteRule "wireguard_endpoints_${type}" "${domainList}" "wireguard_endpoints_${type}_route" "${writeMode}"
        # addSingBoxOutbound "wireguard_out_${type}" "wireguard_out"
        if [[ -n "${domainList}" ]]; then
            addSingBoxOutbound "01_direct_outbound"
        fi

        # outbound
        addSingBoxWireGuardEndpoints "${type}"
    fi
}

# 卸载wireGuard
unInstallWireGuard() {
    local type=$1
    if [[ "${coreInstallType}" == "1" ]]; then

        if [[ "${type}" == "IPv4" ]]; then
            if [[ ! -f "${configPath}wireguard_out_IPv6.json" ]]; then
                rm -rf /etc/v2ray-agent/warp/config >/dev/null 2>&1
            fi
        elif [[ "${type}" == "IPv6" ]]; then
            if [[ ! -f "${configPath}wireguard_out_IPv4.json" ]]; then
                rm -rf /etc/v2ray-agent/warp/config >/dev/null 2>&1
            fi
        fi
    fi

    if [[ -n "${singBoxConfigPath}" ]]; then
        if [[ ! -f "${singBoxConfigPath}wireguard_endpoints_IPv6_route.json" && ! -f "${singBoxConfigPath}wireguard_endpoints_IPv4_route.json" ]]; then
            rm "${singBoxConfigPath}wireguard_outbound.json" >/dev/null 2>&1
            rm -rf /etc/v2ray-agent/warp/config >/dev/null 2>&1
        fi
    fi
}
# 移除WireGuard分流
removeWireGuardRoute() {
    local type=$1
    if [[ "${coreInstallType}" == "1" ]]; then

        unInstallRouting wireguard_out_"${type}" outboundTag

        removeXrayOutbound "wireguard_out_${type}"
        if [[ ! -f "${configPath}IPv4_out.json" ]]; then
            addXrayOutbound IPv4_out
        fi
    fi

    # sing-box
    if [[ -n "${singBoxConfigPath}" ]]; then
        removeSingBoxRouteRule "wireguard_endpoints_${type}"
    fi

    unInstallWireGuard "${type}"
}
# warp分流-第三方IPv4
warpRoutingReg() {
    local type=$2
    echoContent skyBlue "\n进度  $1/${totalProgress} : WARP分流[第三方]"
    echoContent red "=============================================================="

    echoContent yellow "1.查看WARP状态、出口IP与已分流域名"
    echoContent yellow "2.添加或覆盖分流域名"
    echoContent yellow "3.设置WARP全局"
    echoContent yellow "4.卸载WARP分流"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "0.返回智能分流菜单"
    echoContent red "=============================================================="
    read -r -p "请选择 [0-4]: " warpStatus
    if [[ "${warpStatus}" == "0" || -z "${warpStatus}" ]]; then
        routingToolsMenu 1
        return 0
    fi
    if ! [[ "${warpStatus}" =~ ^[1-4]$ ]]; then
        echoContent red " ---> 选择错误，请输入 0-4"
        warpRoutingReg "$1" "${type}"
        return 0
    fi
    installWarpReg || {
        routingToolsMenu 1
        return 0
    }
    readConfigWarpReg || {
        echoContent red " ---> WARP 配置读取或注册失败，请检查网络后重试"
        read -r -p "按回车键返回智能分流菜单..." _
        routingToolsMenu 1
        return 0
    }
    local address=
    if [[ ${type} == "IPv4" ]]; then
        address="172.16.0.2/32"
    elif [[ ${type} == "IPv6" ]]; then
        address="${addressWarpReg}/128"
    else
        echoContent red " ---> IP获取失败，返回上级菜单"
        routingToolsMenu 1
        return 0
    fi

    if [[ "${warpStatus}" == "1" ]]; then
        showWarpStatus "${type}"
        read -r -p "按回车键返回 WARP 分流菜单..." _
        warpRoutingReg "$1" "${type}"
        return 0
    elif [[ "${warpStatus}" == "2" ]]; then
        local hasExistingWarp=false writeMode="append" warpWriteChoice=""
        if [[ "${coreInstallType}" == "1" && -f "${configPath}09_routing.json" ]] &&
            jq -e ".routing.rules[]? | select(.outboundTag==\"wireguard_out_${type}\" and (.protocol == null) and (.inboundTag == null) and (.ip == null) and (.network == null))" "${configPath}09_routing.json" >/dev/null 2>&1; then
            hasExistingWarp=true
        elif [[ -n "${singBoxConfigPath}" && (-f "${singBoxConfigPath}wireguard_endpoints_${type}_route.domains" || -f "${singBoxConfigPath}wireguard_endpoints_${type}_route.json") ]]; then
            hasExistingWarp=true
        fi
        if [[ "${hasExistingWarp}" == "true" ]]; then
            echoContent yellow "\n检测到已有 WARP ${type} 分流域名："
            showWireGuardDomain "${type}"
            echoContent yellow "\n请选择写入模式："
            echoContent green  "  1. 追加到现有列表 [默认]"
            echoContent yellow "  2. 覆盖写入 (清空旧列表并替换为本次录入)"
            read -r -p "请选择 [1-2]: " warpWriteChoice
            if [[ "${warpWriteChoice}" == "2" ]]; then
                writeMode="overwrite"
            fi
        fi

        echoContent yellow "# 注意事项"
        echoContent yellow "# 支持sing-box、Xray-core"
        echoContent yellow "# 录入示例：google（匹配全套 geosite:google，含 googleapis.com）；google.com（仅匹配 *.google.com），多条用英文逗号分隔"
        echoContent yellow "# 使用教程：https://www.v2ray-agent.com/archives/1683226921000 \n"

        read -r -p "请按照上面示例录入域名 (留空取消):" domainList
        if [[ -z "${domainList}" ]]; then
            warpRoutingReg "$1" "${type}"
            return 0
        fi
        addWireGuardRoute "${type}" outboundTag "${domainList}" "${writeMode}"
        echoContent green " ---> 操作完毕 (${writeMode})"

    elif [[ "${warpStatus}" == "3" ]]; then

        echoContent red "=============================================================="
        echoContent yellow "# 注意事项\n"
        echoContent yellow "1.全局激活期间会优先于已有分流与黑名单规则（Xray 保留原规则，取消全局后恢复）"
        echoContent yellow "2.如仅需部分域名走 WARP，请选择菜单 2 添加或覆盖域名\n"
        read -r -p "是否确认设置？[y/n]:" warpOutStatus

        if [[ "${warpOutStatus}" == "y" ]]; then
            readConfigWarpReg || {
                echoContent red " ---> WARP 配置读取或注册失败，请检查网络后重试"
                read -r -p "按回车键返回智能分流菜单..." _
                routingToolsMenu 1
                return 0
            }
            if [[ "${coreInstallType}" == "1" ]]; then
                addXrayOutbound "wireguard_out_${type}"
                if [[ ! -f "${configPath}09_routing.json" ]]; then
                    cat <<EOF >"${configPath}09_routing.json"
{
  "routing": {
    "type": "field",
    "rules": []
  }
}
EOF
                fi
                jqUpdateJsonFile "${configPath}09_routing.json" --arg wgTag "wireguard_out_${type}" '
                  .routing.type = (.routing.type // "field") |
                  .routing.rules = (
                    [{"type":"field","network":"tcp,udp","outboundTag":$wgTag}] +
                    [ (.routing.rules // [])[] | select(((.domain == null) and (.ip == null) and (.inboundTag == null) and (.protocol == null) and (.port == null) and (.source == null) and (.user == null) and (.attrs == null)) | not) ]
                  )' || return 1
                ensureXrayBaseRoutingRules "${configPath}09_routing.json" || return 1
            fi

            if [[ -n "${singBoxConfigPath}" ]]; then
                local otherType="IPv6" wgResolveStrategy="ipv4_only"
                if [[ "${type}" == "IPv6" ]]; then
                    otherType="IPv4"
                    wgResolveStrategy="ipv6_only"
                fi
                removeSingBoxConfig "00_0_ipv6_global_route"
                removeSingBoxConfig "00_0_warp_${otherType}_global_route"
                addSingBoxWireGuardEndpoints "${type}"
                addSingBoxOutbound "01_direct_outbound"
                cat <<EOF >"${singBoxConfigPath}00_0_warp_${type}_global_route.json"
{
  "route": {
    "rules": [
      {
        "inbound": [
          "socks5_inbound"
        ],
        "invert": true,
        "action": "resolve",
        "strategy": "${wgResolveStrategy}"
      },
      {
        "inbound": [
          "socks5_inbound"
        ],
        "invert": true,
        "action": "route",
        "outbound": "wireguard_endpoints_${type}"
      }
    ]
  }
}
EOF
            fi

            echoContent green " ---> WARP全局出站设置完毕"
        else
            echoContent green " ---> 放弃设置"
            warpRoutingReg "$1" "${type}"
            return 0
        fi

    elif [[ "${warpStatus}" == "4" ]]; then
        if [[ "${coreInstallType}" == "1" ]]; then
            unInstallRouting "wireguard_out_${type}" outboundTag

            removeXrayOutbound "wireguard_out_${type}"
            addXrayOutbound "z_direct_outbound"
            ensureXrayBaseRoutingRules "${configPath}09_routing.json" || return 1
        fi

        if [[ -n "${singBoxConfigPath}" ]]; then
            removeSingBoxConfig "00_0_warp_${type}_global_route"
            removeSingBoxConfig "wireguard_endpoints_${type}_route"
            rm -f "${singBoxConfigPath}wireguard_endpoints_${type}_route.domains"

            removeSingBoxConfig "wireguard_endpoints_${type}"
            addSingBoxOutbound "01_direct_outbound"
        fi

        echoContent green " ---> 卸载WARP ${type}分流完毕"
    fi
    reloadCore
    read -r -p "按回车键返回智能分流菜单..." _
    routingToolsMenu 1
}

# 分流工具
routingToolsMenu() {
    readInstallType
    readInstallProtocolType
    echoContent skyBlue "\n========================= 智能分流工具 ========================="
    echoContent yellow "说明：用于服务端出站流量分流，可解锁 ChatGPT / 流媒体或挂载落地机"
    echoContent red "================================================================"
    echoContent yellow "  1. WARP 分流 (第三方 IPv4 出站)"
    echoContent yellow "  2. WARP 分流 (第三方 IPv6 出站)"
    echoContent yellow "  3. IPv6 路由分流"
    echoContent yellow "  4. Socks5 分流 (挂载落地机 / 独立入站)"
    echoContent yellow "  5. DNS 解锁分流"
    echoContent yellow "  6. SNI 反向代理分流"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent skyBlue "  0. 返回主菜单"
    echoContent red "================================================================"
    read -r -p "请选择 [0-6]: " selectType

    case ${selectType} in
    0 | "")
        menu
        ;;
    1)
        warpRoutingReg 1 IPv4
        ;;
    2)
        warpRoutingReg 1 IPv6
        ;;
    3)
        ipv6Routing 1
        ;;
    4)
        socks5Routing
        ;;
    5)
        dnsRouting 1
        ;;
    6 | 7)
        if [[ -n "${singBoxConfigPath}" ]]; then
            echoContent red "\n ---> 此功能不支持Hysteria2、Tuic"
        fi
        sniRouting 1
        ;;
    *)
        echoContent red " ---> 输入编号无效，请重新输入 [0-6]"
        routingToolsMenu 1
        ;;
    esac
}

# VMess+WS+TLS 分流
vmessWSRouting() {
    echoContent skyBlue "\n功能 1/${totalProgress} : VMess+WS+TLS 分流"
    echoContent red "\n=============================================================="
    echoContent yellow "# 注意事项"
    echoContent yellow "# 使用教程：https://www.v2ray-agent.com/archives/1683226921000 \n"

    echoContent yellow "1.添加出站"
    echoContent yellow "2.卸载"
    read -r -p "请选择:" selectType

    case ${selectType} in
    1)
        setVMessWSRoutingOutbounds
        ;;
    2)
        removeVMessWSRouting
        ;;
    esac
}
# Socks5分流
# SOCKS5 inbound setup never upgrades an installed core.
installSocks5InboundTools() {
    [[ "$(id -u)" == 0 ]] || {
        echoContent red ' ---> 需要 root 权限'
        return 1
    }
    if [[ "${release}" == alpine ]]; then
        command -v rc-service >/dev/null && command -v rc-update >/dev/null && [[ -d /run/openrc ]] || {
            echoContent red ' ---> OpenRC 不可用'
            return 1
        }
    else
        command -v systemctl >/dev/null && [[ -d /run/systemd/system ]] || {
            echoContent red ' ---> 需要正在运行的 systemd'
            return 1
        }
    fi
    local tool package
    local -a packages=()
    for tool in curl wget tar jq lsof; do
        command -v "${tool}" >/dev/null 2>&1 || packages+=("${tool}")
    done
    if [[ ! -s /etc/ssl/certs/ca-certificates.crt && ! -s /etc/pki/tls/certs/ca-bundle.crt ]]; then
        packages+=(ca-certificates)
    fi
    if [[ ${#packages[@]} -gt 0 ]]; then
        if [[ "${release}" == ubuntu || "${release}" == debian ]]; then
            ${upgrade} || return 1
        fi
        for package in "${packages[@]}"; do
            ${installType} "${package}" || return 1
        done
    fi
    for tool in curl wget tar jq lsof; do
        command -v "${tool}" >/dev/null 2>&1 || return 1
    done
}

prepareSingBoxCoreForSocks5() {
    local binary=/etc/v2ray-agent/sing-box/sing-box version
    if [[ -e "${binary}" || -L "${binary}" ]]; then
        [[ -x "${binary}" ]] && "${binary}" version >/dev/null 2>&1 || {
            echoContent red ' ---> 已有 sing-box 无法执行，未替换核心'
            return 1
        }
        return 0
    fi
    version=$(curl -fsSL https://api.github.com/repos/SagerNet/sing-box/releases/latest | jq -er '.tag_name') || return 1
    installCoreRelease sing-box "${version}"
}

# Use the service manager, never a process-name match or a configuration generator.
socks5SingBoxService() {
    local action=$1
    if [[ "${release}" == alpine ]]; then
        case "${action}" in
        exists) [[ -f /etc/init.d/sing-box ]] ;;
        enabled) rc-update show default | awk '{print $1}' | grep -qx sing-box ;;
        enable) rc-update add sing-box default ;;
        disable) rc-update del sing-box default ;;
        pid) cat /var/run/sing-box.pid 2>/dev/null ;;
        status | start | stop) rc-service sing-box "${action}" ;;
        remove) rm -f /etc/init.d/sing-box ;;
        esac
    else
        case "${action}" in
        exists) [[ -e /etc/systemd/system/sing-box.service || -L /etc/systemd/system/sing-box.service ]] || systemctl cat sing-box.service >/dev/null 2>&1 ;;
        status) systemctl is-active --quiet sing-box.service ;;
        enabled) systemctl is-enabled --quiet sing-box.service ;;
        enable | disable | start | stop) systemctl "${action}" sing-box.service ;;
        pid) systemctl show -p MainPID --value sing-box.service ;;
        remove) rm -f /etc/systemd/system/sing-box.service && systemctl daemon-reload ;;
        esac
    fi
}

# Journal only rules created by this operation, so rollback never removes user rules.
socks5InboundFirewall() {
    local action=$1 port=$2 journal=$3 backend rulePort status queryStatus
    if [[ "${action}" == remove ]]; then
        [[ -f "${journal}" ]] || return 0
        while read -r backend rulePort; do
            case "${backend}" in
            ufw) ufw --force delete allow "${rulePort}/tcp" || return 1 ;;
            firewalld-runtime) firewall-cmd --zone=public --remove-port="${rulePort}/tcp" || return 1 ;;
            firewalld-permanent) firewall-cmd --zone=public --remove-port="${rulePort}/tcp" --permanent || return 1 ;;
            iptables | ip6tables)
                "${backend}" -C INPUT -p tcp --dport "${rulePort}" -m comment --comment v2ray-agent-socks5 -j ACCEPT 2>/dev/null || continue
                "${backend}" -D INPUT -p tcp --dport "${rulePort}" -m comment --comment v2ray-agent-socks5 -j ACCEPT || return 1
                netfilter-persistent save || return 1
                ;;
            esac
        done <"${journal}"
        return 0
    fi
    if command -v ufw >/dev/null 2>&1; then
        status=$(ufw status) || return 1
        if [[ "${status}" == *'Status: active'* ]]; then
            if ! printf '%s\n' "${status}" | awk -v p="${port}/tcp" '$1==p && $0 ~ /ALLOW/ {found=1} END {exit !found}'; then
                printf 'ufw %s\n' "${port}" >>"${journal}" || return 1
                ufw allow "${port}/tcp" || return 1
            fi
            return 0
        fi
    fi
    if command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
        firewall-cmd --zone=public --query-port="${port}/tcp" --permanent >/dev/null
        queryStatus=$?
        [[ ${queryStatus} -le 1 ]] || return 1
        if [[ ${queryStatus} == 1 ]]; then
            printf 'firewalld-permanent %s\n' "${port}" >>"${journal}" || return 1
            firewall-cmd --zone=public --add-port="${port}/tcp" --permanent || return 1
        fi
        firewall-cmd --zone=public --query-port="${port}/tcp" >/dev/null
        queryStatus=$?
        [[ ${queryStatus} -le 1 ]] || return 1
        if [[ ${queryStatus} == 1 ]]; then
            printf 'firewalld-runtime %s\n' "${port}" >>"${journal}" || return 1
            firewall-cmd --zone=public --add-port="${port}/tcp" || return 1
        fi
    elif command -v netfilter-persistent >/dev/null 2>&1 && systemctl is-active --quiet netfilter-persistent; then
        for backend in iptables ip6tables; do
            command -v "${backend}" >/dev/null 2>&1 || continue
            if ! "${backend}" -C INPUT -p tcp --dport "${port}" -m comment --comment v2ray-agent-socks5 -j ACCEPT 2>/dev/null; then
                printf '%s %s\n' "${backend}" "${port}" >>"${journal}" || return 1
                "${backend}" -I INPUT -p tcp --dport "${port}" -m comment --comment v2ray-agent-socks5 -j ACCEPT || return 1
                netfilter-persistent save || return 1
            fi
        done
    fi
}

socks5PortAvailable() {
    local port=$1 pids pid servicePID oldPort
    [[ "${port}" =~ ^[0-9]{1,5}$ ]] && ((10#${port} >= 1 && 10#${port} <= 65535)) || return 1
    pids=$(lsof -nP -t -iTCP:"${port}" -sTCP:LISTEN 2>/dev/null)
    [[ -n "${pids}" ]] || return 0
    oldPort=$(jq -r '.inbounds[0].listen_port // empty' /etc/v2ray-agent/sing-box/conf/config/20_socks5_inbounds.json 2>/dev/null)
    [[ "${oldPort}" == "$((10#${port}))" ]] || return 1
    socks5SingBoxService status >/dev/null 2>&1 || return 1
    servicePID=$(socks5SingBoxService pid) || return 1
    for pid in ${pids}; do
        [[ "${pid}" == "${servicePID}" ]] || return 1
    done
}

normalizeSocks5Sources() {
    jq -cen --arg input "$1" '
      def ipv4: split(".") as $p | ($p|length)==4 and all($p[]; test("^(0|[1-9][0-9]{0,2})$") and (tonumber<=255));
      def ipv6:
        (if contains(".") then
           split(":") | .[-1] as $tail | if ($tail|ipv4) then .[-1]="0:0" | join(":") else "invalid" end
         else . end) as $ip |
        ($ip|split("::")) as $halves |
        ($ip|split(":")|map(select(length>0))) as $parts |
        ($ip|contains(":::" )|not) and ($halves|length)<=2 and all($parts[]; test("^[0-9a-fA-F]{1,4}$")) and
        (if ($halves|length)==2 then ($parts|length)<8 else ($parts|length)==8 end) and
        (($ip|startswith(":"))|not or ($ip|startswith("::"))) and
        (($ip|endswith(":"))|not or ($ip|endswith("::")));
      $input | split(",") | map(gsub("^\\s+|\\s+$";"")) |
      if length==0 or any(.[]; length==0) then error("Empty source") else . end |
      map(. as $source | split("/") as $p | $p[0] as $ip |
        if ($p|length)>2 or (($ip|ipv4)|not) and (($ip|ipv6)|not) then error("Invalid IP/CIDR")
        elif ($p|length)==2 and (($p[1]|test("^[0-9]{1,3}$"))|not) then error("Invalid prefix")
        elif ($p|length)==2 and ($p[1]|tonumber)>(if ($ip|contains(":")) then 128 else 32 end) then error("Invalid prefix")
        else $ip + "/" + (if ($p|length)==2 then ($p[1]|tonumber|tostring) elif ($ip|contains(":")) then "128" else "32" end) end) | unique'
}

# Generate all input in a private candidate directory, without touching live files.
generateSocks5InboundConfig() {
    local target=$1 port=$2 credential=$3 sources=$4 strategy=$5 domains=$6 listen=$7
    local merged rule domain name rules='[]' sets='[]' allow='[]' client
    local LC_ALL=C
    local binary=/etc/v2ray-agent/sing-box/sing-box
    [[ -n "${credential}" ]] || credential=$("${binary}" generate uuid) || return 1
    [[ -n "${credential}" && ${#credential} -le 255 ]] || return 1
    merged=$(jq -s '.' "${target}"/*.json) || return 1
    jq -n --argjson port "${port}" --arg user "${credential}" --arg listen "${listen}" \
        '{inbounds:[{type:"socks",tag:"socks5_inbound",listen:$listen,listen_port:$port,users:[{username:$user,password:$user}]}]}' \
        >"${target}/20_socks5_inbounds.json" || return 1
    if ! jq -e 'any(.[]|.outbounds[]?; .tag=="01_direct_outbound")' <<<"${merged}" >/dev/null; then
        [[ ! -e "${target}/01_direct_outbound.json" ]] || return 1
        jq -n '{outbounds:[{type:"direct",tag:"01_direct_outbound"}]}' >"${target}/01_direct_outbound.json" || return 1
    elif ! jq -e '[.[]|.outbounds[]?|select(.tag=="01_direct_outbound")]|length==1 and .[0].type=="direct" and (.[0].detour // "")==""' <<<"${merged}" >/dev/null; then
        return 1
    fi
    if ! jq -e 'any(.[]|.dns.servers[]?; .tag=="local")' <<<"${merged}" >/dev/null; then
        # Separate fragment: never rewrite an existing DNS file or resolver.
        [[ ! -e "${target}/00_socks5_dns.json" ]] || return 1
        jq -n '{dns:{servers:[{type:"local",tag:"local"}]}}' >"${target}/00_socks5_dns.json" || return 1
    elif ! jq -e '[.[]|.dns.servers[]?|select(.tag=="local")]|length==1 and (.[0].type=="local" or .[0].address=="local") and (.[0].detour // "")==""' <<<"${merged}" >/dev/null; then
        echoContent red ' ---> local DNS 标签与本功能不兼容'
        return 1
    fi
    if [[ "${domains}" != '*' ]]; then
        while IFS= read -r domain; do
            domain=$(printf '%s' "${domain}" | tr '[:upper:]' '[:lower:]' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
            [[ -n "${domain}" ]] || return 1
            name=
            if [[ "${domain}" == geosite:* || "${domain}" == rule-set:* ]]; then
                name=${domain#*:}
                [[ "${name}" =~ ^[a-z0-9_-]+$ ]] || return 1
            elif isDomainFormat "${domain}"; then
                rule=$(jq -n --arg d "${domain}" '{domain_suffix:[$d]}') || return 1
            else
                name=$(getDLCGeositeName "${domain}" /etc/v2ray-agent/sing-box)
                [[ -n "${name}" ]] || {
                    echoContent red " ---> 未知域名或规则集： ${domain}"
                    return 1
                }
            fi
            if [[ -n "${name}" ]]; then
                sets=$(jq --arg n "${name}" '. + [{type:"remote",tag:("socks5_"+$n),format:"binary",url:("https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set/geosite-"+$n+".srs"),http_client:"rule_set_http"}] | unique_by(.tag)' <<<"${sets}") || return 1
                rule=$(jq -n --arg n "${name}" '{rule_set:[("socks5_"+$n)]}') || return 1
            fi
            allow=$(jq --argjson r "${rule}" '.+[$r]' <<<"${allow}") || return 1
        done < <(printf '%s\n' "${domains}" | tr ',' '\n')
    else
        allow='[{}]'
    fi
    if [[ "${sets}" != '[]' ]]; then
        if ! jq -e 'any(.[]|.http_clients[]?; .tag=="rule_set_http")' <<<"${merged}" >/dev/null; then
            [[ ! -e "${target}/00_socks5_http.json" ]] || return 1
            client=$(jq -n '{http_clients:[{tag:"rule_set_http"}]}') || return 1
            printf '%s\n' "${client}" >"${target}/00_socks5_http.json" || return 1
        elif ! jq -e '[.[]|.http_clients[]?|select(.tag=="rule_set_http")]|length==1 and (.[0].detour // "")==""' <<<"${merged}" >/dev/null; then
            echoContent red ' ---> rule_set_http 标签与本功能不兼容'
            return 1
        fi
    fi
    rules=$(jq -n --argjson sources "${sources}" --arg strategy "${strategy}" --argjson allow "${allow}" '
      [{type:"logical",mode:"and",rules:[{inbound:["socks5_inbound"]},{source_ip_cidr:$sources,invert:true}],action:"reject"},
       {inbound:["socks5_inbound"],action:"sniff",timeout:"1s"},
       {inbound:["socks5_inbound"],action:"resolve",server:"local",strategy:$strategy}]
      + ($allow|map(.+{inbound:["socks5_inbound"],source_ip_cidr:$sources,action:"route",outbound:"01_direct_outbound"}))
      + [{inbound:["socks5_inbound"],action:"reject"}]') || return 1
    jq -n --argjson rules "${rules}" --argjson sets "${sets}" \
        '{route:{rules:$rules}} | if ($sets|length)>0 then .route.rule_set=$sets else . end' \
        >"${target}/00_socks5_guard.json" || return 1
    chmod 600 "${target}/20_socks5_inbounds.json" "${target}/00_socks5_guard.json" "${target}"/00_socks5_*.json
}

checkSocks5Candidate() {
    local candidate=$1 output=$2
    /etc/v2ray-agent/sing-box/sing-box merge "${output}" -C "${candidate}" -D /etc/v2ray-agent/sing-box/conf/ || return 1
    if declare -F socks5OutboundPrepareSingBoxMerged >/dev/null; then
        socks5OutboundPrepareSingBoxMerged "${output}" "${output%/*}" "${candidate}" || return 1
    fi
    /etc/v2ray-agent/sing-box/sing-box check -c "${output}" -D /etc/v2ray-agent/sing-box/conf/ || return 1
    # Earlier rejection is safe; no forwarding rule may bypass the inbound guard.
    jq -e '
      .route.rules as $r |
      ([$r|to_entries[]|select(.value.type=="logical" and (.value.rules[0].inbound | if type=="array" then . else [.] end)==["socks5_inbound"] and .value.action=="reject")|.key][0]) as $start |
      $start!=null and all($r[:$start][];
        (.action=="sniff" or .action=="resolve" or .action=="route-options" or .action=="reject"))' "${output}" >/dev/null
}

# Install, replace rules, and uninstall share the same commit/rollback path.
commitSocks5Inbound() (
    umask 077
    local mode=$1 port=${2:-} credential=${3:-} sources=${4:-} strategy=${5:-} domains=${6:-} listen=${7:-::}
    local root=/etc/v2ray-agent/sing-box/conf work candidate hadConfig=false hadMain=false
    local wasRunning=false wasEnabled=false hadService=false published=false serviceTouched=false success=false
    local remaining=0 pid attempt rollbackFailed=false hadFirewall=false
    trap 'exit 1' HUP INT TERM
    mkdir -p "${root}" || return 1
    work=$(mktemp -d "${root}/.socks5.XXXXXX") || return 1
    candidate="${work}/candidate"
    socks5SingBoxService exists && hadService=true
    socks5SingBoxService status >/dev/null 2>&1 && wasRunning=true
    socks5SingBoxService enabled >/dev/null 2>&1 && wasEnabled=true
    # Rollback restores the exact previous main file and starts it without merging.
    trap '
        if [[ "${success}" != true ]]; then
            if [[ "${serviceTouched}" == true ]]; then
                if socks5SingBoxService exists; then socks5SingBoxService stop || rollbackFailed=true; fi
            fi
            if [[ "${published}" == true ]]; then
                rm -rf "${root}/config"
                if [[ "${hadConfig}" == true ]]; then mv "${work}/original" "${root}/config" || rollbackFailed=true; fi
                if [[ "${hadMain}" == true ]]; then cp -p "${work}/main.json" "${root}/config.json" || rollbackFailed=true
                else rm -f "${root}/config.json"; fi
            fi
            socks5InboundFirewall remove "" "${work}/new-firewall" || rollbackFailed=true
            if [[ "${published}" == true ]]; then
                if [[ "${hadFirewall}" == true ]]; then cp "${work}/firewall" "${root}/socks5-firewall" || rollbackFailed=true
                else rm -f "${root}/socks5-firewall"; fi
            fi
            if [[ "${serviceTouched}" == true ]]; then
                if [[ "${hadService}" != true ]]; then
                    if socks5SingBoxService exists; then socks5SingBoxService disable >/dev/null 2>&1; socks5SingBoxService remove || rollbackFailed=true; fi
                else
                    if [[ "${wasEnabled}" == true ]]; then socks5SingBoxService enable || rollbackFailed=true
                    else socks5SingBoxService disable || rollbackFailed=true; fi
                    if [[ "${wasRunning}" == true ]]; then socks5SingBoxService start || rollbackFailed=true; fi
                fi
            fi
        fi
        if [[ "${rollbackFailed}" == true ]]; then echoContent red " ---> 恢复失败，备份保留于： ${work}"
        else rm -rf "${work}"; fi
    ' EXIT
    if [[ -f "${root}/socks5-firewall" ]]; then
        cp "${root}/socks5-firewall" "${work}/firewall" || return 1
        hadFirewall=true
    fi
    mkdir "${candidate}" || return 1
    if [[ -d "${root}/config" ]]; then
        cp -pR "${root}/config/." "${candidate}/" || return 1
        hadConfig=true
    fi
    if [[ -f "${root}/config.json" ]]; then
        cp -p "${root}/config.json" "${work}/main.json" || return 1
        chmod 600 "${work}/main.json" || return 1
        hadMain=true
        if [[ -z "$(find "${candidate}" -name '*.json' -print -quit)" ]]; then
            cp "${work}/main.json" "${candidate}/00_socks5_base.json" || return 1
        fi
    fi
    find "${candidate}" -type f -name '*.json' -exec chmod 600 {} + || return 1
    # Do not migrate legacy SOCKS5 layouts or erase unrelated configuration.
    [[ ! -f "${candidate}/socks5_02_inbound_route.json" ]] || {
        echoContent red ' ---> 检测到旧版 SOCKS5 配置，请先自行清理该功能的旧配置；未做修改'
        return 1
    }
    if [[ "${mode}" == remove ]]; then
        rm -f "${candidate}/20_socks5_inbounds.json" "${candidate}/00_socks5_guard.json"
    else
        socks5PortAvailable "${port}" || {
            echoContent red ' ---> 端口无效或已被占用'
            return 1
        }
        # Empty directories need a base object for jq -s and sing-box merge.
        [[ -n "$(find "${candidate}" -name '*.json' -print -quit)" ]] || printf '{}\n' >"${candidate}/00_socks5_base.json"
        generateSocks5InboundConfig "${candidate}" "${port}" "${credential}" "${sources}" "${strategy}" "${domains}" "${listen}" || return 1
    fi
    if [[ "${mode}" == remove ]]; then
        /etc/v2ray-agent/sing-box/sing-box merge "${work}/config.json" -C "${candidate}" -D "${root}" || return 1
        if declare -F socks5OutboundPrepareSingBoxMerged >/dev/null; then
            socks5OutboundPrepareSingBoxMerged "${work}/config.json" "${work}" "${candidate}" || return 1
        fi
        /etc/v2ray-agent/sing-box/sing-box check -c "${work}/config.json" -D "${root}" || return 1
    else
        checkSocks5Candidate "${candidate}" "${work}/config.json" || return 1
    fi
    remaining=$(jq '[.inbounds[]?]|length' "${work}/config.json") || return 1
    # Existing service definitions must load the configuration we validated.
    if [[ "${hadService}" == true ]]; then
        if [[ "${release}" == alpine ]]; then
            grep -Fxq 'command="/etc/v2ray-agent/sing-box/sing-box"' /etc/init.d/sing-box &&
                grep -Fxq 'command_args="run -c /etc/v2ray-agent/sing-box/conf/config.json"' /etc/init.d/sing-box || {
                echoContent red ' ---> 已有服务使用不同的启动命令或配置路径'
                return 1
            }
        else
            systemctl show -p ExecStart --value sing-box.service | grep -Fq 'argv[]=/etc/v2ray-agent/sing-box/sing-box run -c /etc/v2ray-agent/sing-box/conf/config.json ;' || {
                echoContent red ' ---> 已有服务使用不同的启动命令或配置路径'
                return 1
            }
        fi
    fi
    serviceTouched=true
    if [[ "${wasRunning}" == true ]]; then socks5SingBoxService stop || return 1; fi
    if [[ "${hadConfig}" == true ]]; then mv "${root}/config" "${work}/original" || return 1; fi
    published=true
    if [[ "${hadConfig}" == true ]]; then
        find "${work}/original" -type f -name '*.json' -exec chmod 600 {} + || return 1
    fi
    mv "${candidate}" "${root}/config" || return 1
    chmod 600 "${work}/config.json" && mv "${work}/config.json" "${root}/config.json" || return 1
    if [[ "${mode}" != remove ]]; then
        [[ "${hadService}" == true ]] || installSingBoxService 1 defer || return 1
        socks5InboundFirewall add "${port}" "${work}/new-firewall" || return 1
    fi
    if ((remaining > 0)) && [[ "${mode}" != remove || "${wasRunning}" == true ]]; then
        socks5SingBoxService start || return 1
        for ((attempt = 1; attempt <= 30; attempt++)); do
            if socks5SingBoxService status >/dev/null 2>&1; then
                if [[ "${mode}" == remove ]]; then break; fi
                pid=$(socks5SingBoxService pid) || return 1
                if [[ "${pid}" =~ ^[1-9][0-9]*$ ]] && lsof -nP -a -p "${pid}" -iTCP:"${port}" -sTCP:LISTEN >/dev/null 2>&1; then break; fi
            fi
            [[ "${attempt}" != 30 ]] || return 1
            sleep 1
        done
        if [[ "${mode}" != remove || "${wasEnabled}" == true ]]; then socks5SingBoxService enable || return 1; fi
    elif ((remaining == 0)) && [[ "${hadService}" == true ]]; then
        socks5SingBoxService disable || return 1
    fi
    if [[ -f "${work}/new-firewall" ]]; then
        cat "${work}/new-firewall" >>"${root}/socks5-firewall" || return 1
    fi
    success=true
    if [[ "${mode}" == remove && -f "${root}/socks5-firewall" ]]; then
        if socks5InboundFirewall remove '' "${root}/socks5-firewall"; then
            rm -f "${root}/socks5-firewall"
        else
            echoContent yellow ' ---> 入站已卸载，部分托管防火墙规则清理失败'
            return 1
        fi
    fi
)

# Export only connection fields; wildcard listen addresses are not remote endpoints.
socks5InboundShareConfig() {
    local inbound=${1:-/etc/v2ray-agent/sing-box/conf/config/20_socks5_inbounds.json} server
    server=$(jq -er '.inbounds[0].listen' "$inbound") || return 1
    case "$server" in '::' | '0.0.0.0' | '') server=$(getPublicIP) ;; esac
    if [[ -z "$server" ]]; then
        socks5OutboundText '未获取到公网地址，请在出站手动填写地址、端口和账号密码' 'Public address unavailable; enter the address, port and credentials manually'
        return 0
    fi
    echo
    socks5OutboundText '复制下一整行，在添加出站的地址处粘贴（包含账号密码）：' 'Copy the entire next line into the outbound address prompt (includes credentials):'
    echo
    jq -c --arg server "$server" '.inbounds[0] |
      {server:$server,server_port:.listen_port,username:(.users[0].username // ""),password:(.users[0].password // "")}' "$inbound"
}

installSocks5InboundStandalone() {
    local port credential strategy sources domains allowAll listen
    echoContent skyBlue ' ---> SOCKS5 入站（sing-box）'
    echo
    read -r -p '监听地址 [默认 ::]: ' listen || return 1
    listen=${listen:-::}
    echo
    read -r -p '端口 [默认随机]: ' port || return 1
    port=${port:-$((RANDOM % 50001 + 10000))}
    [[ "${port}" =~ ^[0-9]{1,5}$ ]] && ((10#${port} >= 1 && 10#${port} <= 65535)) || return 1
    port=$((10#${port}))
    echo
    read -r -p '用户名/密码 UUID [默认随机]: ' credential || return 1
    echo
    read -r -p 'DNS 解析策略 [1=IPv4，2=IPv6，默认 1]: ' strategy || return 1
    case "${strategy}" in '' | 1) strategy=ipv4_only ;; 2) strategy=ipv6_only ;; *) return 1 ;; esac
    while true; do
        echo
        read -r -p '允许的来源 IP/CIDR（逗号分隔）: ' sources || return 1
        [[ -n "${sources//[[:space:]]/}" ]] && break
        echoContent yellow ' ---> 来源 IP/CIDR 不能为空，请重新输入'
    done
    echo
    read -r -p '是否允许所有目标？[y/n]: ' allowAll || return 1
    case "${allowAll}" in y | Y) domains='*' ;; n | N)
        echo
        read -r -p '域名或规则集（逗号分隔）: ' domains || return 1
        [[ -n "${domains}" ]] || return 1
        ;;
    *) return 1 ;; esac
    installSocks5InboundTools || return 1
    sources=$(normalizeSocks5Sources "${sources}") || return 1
    # Check before download as well as immediately before publishing.
    socks5PortAvailable "${port}" || {
        echoContent red ' ---> 端口无效或已被占用'
        return 1
    }
    prepareSingBoxCoreForSocks5 || return 1
    if ! commitSocks5Inbound install "${port}" "${credential}" "${sources}" "${strategy}" "${domains}" "${listen}"; then
        echoContent red ' ---> SOCKS5 安装失败，请查看上方错误'
        return 1
    fi
    readInstallType
    readInstallProtocolType
    echo
    echoContent green ' ---> SOCKS5 入站安装成功'
    jq '{listen:.inbounds[0].listen,port:.inbounds[0].listen_port,users:.inbounds[0].users}' /etc/v2ray-agent/sing-box/conf/config/20_socks5_inbounds.json
    socks5InboundShareConfig
}

updateSocks5InboundRules() {
    local inbound=/etc/v2ray-agent/sing-box/conf/config/20_socks5_inbounds.json
    [[ -f "${inbound}" && -f /etc/v2ray-agent/sing-box/conf/config/00_socks5_guard.json ]] || {
        echoContent red ' ---> 未安装本版本 SOCKS5 入站 '
        return 1
    }
    # Reuse the same transaction; the existing inbound is never regenerated from defaults.
    local sources domains allowAll strategy
    while true; do
        read -r -p '允许的来源 IP/CIDR（逗号分隔）: ' sources || return 1
        [[ -n "${sources//[[:space:]]/}" ]] && break
        echoContent yellow ' ---> 来源 IP/CIDR 不能为空，请重新输入'
    done
    sources=$(normalizeSocks5Sources "${sources}") || return 1
    read -r -p '是否允许所有目标？[y/n]: ' allowAll || return 1
    case "${allowAll}" in y | Y) domains='*' ;; n | N)
        read -r -p '域名或规则集（逗号分隔）: ' domains || return 1
        [[ -n "${domains}" ]] || return 1
        ;;
    *) return 1 ;; esac
    strategy=$(jq -r '.route.rules[]|select(.action=="resolve")|.strategy' /etc/v2ray-agent/sing-box/conf/config/00_socks5_guard.json) || return 1
    commitSocks5Inbound install "$(jq -r '.inbounds[0].listen_port' "${inbound}")" \
        "$(jq -r '.inbounds[0].users[0].password' "${inbound}")" "${sources}" "${strategy}" "${domains}" "$(jq -r '.inbounds[0].listen' "${inbound}")"
}

socks5Routing() {
    echoContent skyBlue "\n功能 1/${totalProgress} : Socks5分流"
    echoContent red "\n=============================================================="
    echoContent red "# 注意事项"
    echoContent yellow "# 流量明文访问"

    echoContent yellow "# 仅限正常网络环境下设备间流量转发，禁止用于代理访问。"
    echoContent yellow "# 使用教程：https://www.v2ray-agent.com/archives/1683226921000#heading-5 \n"

    echoContent yellow "1.连接落地机（SOCKS5 出站）"
    echoContent yellow "2.搭建落地机（SOCKS5 入站）"
    echoContent yellow "3.卸载"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "0.返回智能分流菜单"
    echoContent red "=============================================================="
    read -r -p "请选择 [0-3]: " selectType

    case ${selectType} in
    0 | "")
        routingToolsMenu 1
        ;;
    1)
        if [[ -z "${coreInstallType}" ]]; then
            echoContent red " ---> 未安装任意协议，请使用 1.安装 或者 2.任意组合安装 进行安装后使用"
            read -r -p "按回车键返回 Socks5 分流菜单..." _
            socks5Routing
            return 0
        fi
        socks5OutboundRoutingMenu
        socks5Routing
        ;;
    2)
        socks5InboundRoutingMenu
        ;;
    3)
        removeSocks5Routing
        read -r -p "按回车键返回 Socks5 分流菜单..." _
        socks5Routing
        ;;
    *)
        echoContent red " ---> 选择错误，请输入 0-3"
        socks5Routing
        ;;
    esac
}
# Socks5入站菜单
socks5InboundRoutingMenu() {
    readInstallType
    echoContent skyBlue "\n功能 1/1 : Socks5入站"
    echoContent red "\n=============================================================="

    echoContent yellow "1.安装Socks5入站"
    echoContent yellow "2.查看分流规则"
    echoContent yellow "3.添加分流规则"
    echoContent yellow "4.查看入站配置"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "0.返回 Socks5 分流菜单"
    echoContent red "=============================================================="
    read -r -p "请选择 [0-4]: " selectType
    case ${selectType} in
    0 | "")
        socks5Routing
        ;;
    1)
        installSocks5InboundStandalone
        read -r -p "按回车键返回 Socks5 入站菜单..." _
        socks5InboundRoutingMenu
        ;;
    2)
        if [[ -f /etc/v2ray-agent/sing-box/conf/config/00_socks5_guard.json ]]; then
            jq '.route' /etc/v2ray-agent/sing-box/conf/config/00_socks5_guard.json
        else
            echoContent red " ---> 未安装相应功能"
        fi
        read -r -p "按回车键返回 Socks5 入站菜单..." _
        socks5InboundRoutingMenu
        ;;
    3)
        updateSocks5InboundRules
        read -r -p "按回车键返回 Socks5 入站菜单..." _
        socks5InboundRoutingMenu
        ;;
    4)
        if [[ -f "/etc/v2ray-agent/sing-box/conf/config/20_socks5_inbounds.json" ]]; then
            echoContent yellow "\n ---> 下列内容需要配置到其他机器的出站，请不要进行代理行为\n"
            echoContent green " 端口：$(jq .inbounds[0].listen_port /etc/v2ray-agent/sing-box/conf/config/20_socks5_inbounds.json)"
            echoContent green " 用户名称：$(jq -r .inbounds[0].users[0].username /etc/v2ray-agent/sing-box/conf/config/20_socks5_inbounds.json)"
            echoContent green " 用户密码：$(jq -r .inbounds[0].users[0].password /etc/v2ray-agent/sing-box/conf/config/20_socks5_inbounds.json)"
            socks5InboundShareConfig
        else
            echoContent red " ---> 未安装相应功能"
        fi
        read -r -p "按回车键返回 Socks5 入站菜单..." _
        socks5InboundRoutingMenu
        ;;
    *)
        echoContent red " ---> 选择错误，请输入 0-4"
        socks5InboundRoutingMenu
        ;;
    esac

}

# Xray routing sources are compiled once; inbound fragments never own routing.
xrayRoutingPaths() {
    xrRoot="${socks5OutboundRoot:-/etc/v2ray-agent}/xray"
    xrBin="$xrRoot/xray"
}

xrayRoutingInitPolicy() {
    local policy=$1
    [[ -f "$policy" ]] || printf '%s\n' \
        '{"version":1,"mode":"rules","global_outbound_tag":null,"rule_default_outbound_tag":"z_direct_outbound"}' >"$policy"
}

xrayRoutingError() {
    socks5OutboundText "统一路由未应用：$1" "Unified routing was not applied: $1" >&2
    return 1
}

# Operates on a disposable directory only. policy and managed are outside confdir.
xrayRoutingCompile() (
    local dir=$1 policy=$2 managed=$3 file tag guard='[]' names
    xrayRoutingPaths
    local scratch
    scratch=$(mktemp -d "${dir%/*}/.routing-build.XXXXXX") || return 1
    trap 'rm -rf "$scratch"' EXIT
    for file in "$dir/"*.json; do
        [[ -f "$file" ]] || continue
        jq -e 'type=="object"' "$file" >/dev/null || return 1
        case "${file##*/}" in
        09_routing.json | zz_socks5_routes.json) ;;
        *)
            jq -e '.routing==null' "$file" >/dev/null || { xrayRoutingError "$file: custom routing conflict"; return 1; }
            ;;
        esac
    done
    jq -e '(keys|sort)==["global_outbound_tag","mode","rule_default_outbound_tag","version"] and
      .version==1 and (.mode|IN("rules","global")) and
      (.rule_default_outbound_tag|type=="string" and length>0) and
      (if .mode=="global" then (.global_outbound_tag|type=="string" and length>0) else .global_outbound_tag==null end)' \
        "$policy" >/dev/null || { xrayRoutingError 'invalid routing-policy.json'; return 1; }
    for file in "$dir/07_VLESS_vision_reality_inbounds.json" "$dir/14_VLESS_XHTTP_TLS_inbounds.json"; do
        [[ -f "$file" ]] || continue
        if [[ "${file##*/}" == 07* ]]; then tag=dokodemo-in-VLESSReality; else tag=dokodemo-in-VLESSXHTTPTLS; fi
        jq -e --arg tag "$tag" '
          [.inbounds[]|select(.tag==$tag)] as $ins |
          ($ins|length)==1 and $ins[0].protocol=="dokodemo-door" and
          $ins[0].settings.address=="127.0.0.1" and $ins[0].settings.network=="tcp" and
          ($ins[0].settings.port as $port | any(.inbounds[];
            .listen=="127.0.0.1" and .port==$port and .protocol=="vless"))' "$file" >/dev/null || {
            xrayRoutingError "$file: invalid local forwarding target"; return 1
        }
        if [[ "$tag" == dokodemo-in-VLESSReality ]]; then
            names=$(jq -ce '[.inbounds[]|select(.streamSettings.security=="reality")|
              .streamSettings.realitySettings.serverNames[]] |
              if length>0 and all(.[];type=="string" and test("^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$"))
              then map("full:"+ascii_downcase)|unique else error("invalid REALITY serverNames") end' "$file") || return 1
            guard=$(jq -c --argjson names "$names" '.+[
              {ruleTag:"agent_guard_reality_sni_allow",type:"field",inboundTag:["dokodemo-in-VLESSReality"],domain:$names,outboundTag:"z_direct_outbound"},
              {ruleTag:"agent_guard_reality_sni_deny",type:"field",inboundTag:["dokodemo-in-VLESSReality"],outboundTag:"blackhole_out"}]' <<<"$guard") || return 1
            jq -e '.inbounds[] | select(.tag=="dokodemo-in-VLESSReality") |
              .sniffing.enabled==true and .sniffing.routeOnly==true and
              (.sniffing.destOverride|index("tls"))!=null' "$file" >/dev/null || {
                xrayRoutingError "$file: TLS sniffing is required for the REALITY entrance"; return 1
            }
        else
            guard=$(jq -c '.+[{ruleTag:"agent_guard_xhttp_tls_loopback",type:"field",inboundTag:["dokodemo-in-VLESSXHTTPTLS"],outboundTag:"z_direct_outbound"}]' <<<"$guard") || return 1
        fi
    done
    for tag in $(jq -r 'map(.outboundTag)|unique[]' <<<"$guard"); do
        jq -s --arg tag "$tag" '[.[]|.outbounds[]?|select(.tag==$tag)]' "$dir/"*.json >"$scratch/outbound.json" || return 1
        if jq -e 'length==0' "$scratch/outbound.json" >/dev/null; then
            jq -n --arg tag "$tag" '{outbounds:[{tag:$tag,protocol:(if $tag=="blackhole_out" then "blackhole" else "freedom" end)}]}' \
                >"$dir/${tag}.json" || return 1
        else
            jq -e --arg tag "$tag" 'length==1 and
              (if $tag=="blackhole_out" then .[0].protocol=="blackhole" else
                .[0].protocol=="freedom" and (.[0].proxySettings==null) and
                (.[0].streamSettings.sockopt.dialerProxy==null) and
                ((.[0].settings.domainStrategy // "AsIs")|IN("AsIs","UseIP")) end)' \
                "$scratch/outbound.json" >/dev/null || { xrayRoutingError "$tag: conflicting outbound"; return 1; }
        fi
    done
    [[ -f "$dir/09_routing.json" ]] || initXrayRoutingRules "$dir/09_routing.json" || return 1
    jq -e '.routing|type=="object" and (.rules|type=="array")' "$dir/09_routing.json" >/dev/null || return 1
    # Reserved names are accepted only with the exact managed match/target shape.
    jq -e '
      all(.routing.rules[]?; if (.ruleTag // ""|startswith("agent_guard_")) then
        ((keys-["ruleTag","type","inboundTag","outboundTag","domain"])|length)==0 and
        .type=="field" and
        (if .ruleTag=="agent_guard_xhttp_tls_loopback" then
           .inboundTag==["dokodemo-in-VLESSXHTTPTLS"] and .outboundTag=="z_direct_outbound" and .domain==null
         elif .ruleTag=="agent_guard_reality_sni_allow" then
           .inboundTag==["dokodemo-in-VLESSReality"] and .outboundTag=="z_direct_outbound" and
           (.domain|type=="array" and length>0 and all(.[];startswith("full:")))
         elif .ruleTag=="agent_guard_reality_sni_deny" then
           .inboundTag==["dokodemo-in-VLESSReality"] and .outboundTag=="blackhole_out" and .domain==null
         else false end)
      else true end)' "$dir/09_routing.json" >/dev/null || {
        xrayRoutingError 'reserved entrance rule name conflicts with a custom rule'; return 1;
    }
    # Reserve only our named rules (and upgrade any legacy dokodemo-in guards); do not classify arbitrary blackholes as entrance guards.
    jq --argjson guard "$guard" '
      .routing.type=(.routing.type // "field") |
      .routing.rules=($guard+[(.routing.rules // [])[]|
        select(((.ruleTag // ""|startswith("agent_guard_"))|not) and
               (((.inboundTag // [])|any(test("^dokodemo-in-VLESS(Reality|XHTTPTLS)$")))|not))])' \
        "$dir/09_routing.json" >"$scratch/source.json" || return 1
    jq -cS . "$scratch/source.json" >"$scratch/new-canonical" || return 1
    jq -cS . "$dir/09_routing.json" >"$scratch/old-canonical" || return 1
    if ! cmp -s "$scratch/new-canonical" "$scratch/old-canonical"; then
        mv "$scratch/source.json" "$dir/09_routing.json" || return 1
    fi
    # Extract fork lossless global catchall if present, and strip bare catchall rules before ordering.
    jq 'first(.routing.rules[] | select(
          (.outboundTag // "" | test("^(IPv6_out|wireguard_out_IPv[46])$")) and
          (.domain == null) and (.ip == null) and (.inboundTag == null) and
          (.protocol == null) and (.port == null) and (.source == null) and
          (.user == null) and (.attrs == null))) // null' "$dir/09_routing.json" >"$scratch/lossless-global.json" || return 1
    jq '[.routing.rules[]|select(
          ((.ruleTag // ""|startswith("agent_guard_"))|not) and
          (((.domain == null) and (.ip == null) and (.inboundTag == null) and
            (.protocol == null) and (.port == null) and (.source == null) and
            (.user == null) and (.attrs == null))|not))]' \
        "$dir/09_routing.json" >"$scratch/rules.json" || return 1
    # Retain existing rule-mode ordering, including explicit denials before SOCKS5 all-routes.
    if jq -e '(.rules|length)==0' "$managed" >/dev/null; then
        cp "$scratch/rules.json" "$scratch/ordered.json" || return 1
    else
        socks5OutboundOrder xray "$scratch/rules.json" "$managed" >"$scratch/ordered.json" || return 1
    fi
    jq --slurpfile policy "$policy" --slurpfile m "$managed" --slurpfile rules "$scratch/ordered.json" --slurpfile global "$scratch/lossless-global.json" --argjson guards "$guard" '
      $policy[0] as $p |
      .routing.rules=($guards +
        if $p.mode=="global" then
          [{ruleTag:"agent_global",type:"field",network:"tcp,udp",outboundTag:$p.global_outbound_tag}]
        else
          (if $global[0] != null then [$global[0]] else [] end) +
          $rules[0] +
          [{ruleTag:"agent_default",type:"field",network:"tcp,udp",
            outboundTag:($m[0].default_tag // $p.rule_default_outbound_tag)}]
        end) |
      {routing:.routing}' "$dir/09_routing.json" >"$dir/zz_socks5_routes.json" || return 1
    # A missing/removed target must never fall back silently to direct.
    jq -es --slurpfile p "$policy" --slurpfile r "$dir/zz_socks5_routes.json" '
      [.[]|.outbounds[]?.tag] as $tags |
      (($tags|length)==($tags|unique|length)) and
      all(($r[0].routing.rules[]?.outboundTag, $p[0].rule_default_outbound_tag);
        . as $tag | ($tags|index($tag))!=null)' "$dir/"*.json >/dev/null || {
        xrayRoutingError 'missing or duplicate outbound tag'; return 1;
    }
    "$xrBin" run -test -confdir "$dir" >"$scratch/check.log" 2>&1 || { cat "$scratch/check.log" >&2; return 1; }
    "$xrBin" run -dump -confdir "$dir" >"$scratch/merged.json" 2>/dev/null || return 1
    jq -e --slurpfile expected "$dir/zz_socks5_routes.json" '.routing==$expected[0].routing' \
        "$scratch/merged.json" >/dev/null || { xrayRoutingError 'final routing was overridden'; return 1; }
)

xrayRoutingLock() {
    local owner
    if ! mkdir "$xrRoot/.routing-lock" 2>/dev/null; then
        owner=$(cat "$xrRoot/.routing-lock/pid" 2>/dev/null) || return 1
        [[ "$owner" =~ ^[0-9]+$ ]] || return 1
        kill -0 "$owner" 2>/dev/null && return 1
        rm -f "$xrRoot/.routing-lock/pid" && rmdir "$xrRoot/.routing-lock" &&
            mkdir "$xrRoot/.routing-lock" || return 1
    fi
    # BASHPID is not available on all supported Bash versions. A child prints its parent's PID.
    sh -c 'echo "$PPID"' >"$xrRoot/.routing-lock/pid"
}

xrayRoutingUnlock() {
    rm -f "$xrRoot/.routing-lock/pid"
    rmdir "$xrRoot/.routing-lock"
}

xrayRoutingRunning() {
    pgrep -f "^${xrBin} run" >/dev/null 2>&1
}

clearSocks5Routing() {
    local state=$1 core=$2
    socks5OutboundJsonWrite "$state/routes.json" --arg core "$core" '
      (if .version==2 and (.rules|type)=="array" and (has("routes")|not) then
         .rules |= map(select(.core!=$core))
       else
         .routes |= map(select(.core!=$core))
       end) | .defaults[$core]=null'
}

# Publish a verified candidate with a persistent rollback journal outside confdir.
# Traps restore ordinary failures/signals; a later script invocation recovers an interrupted journal.
xrayRoutingApply() (
    umask 077
    xrayRoutingPaths
    socks5OutboundPaths
    local mode=${1:-keep} restart=${2:-false} file name work success=false published=false running=false
    [[ -d "$xrRoot/conf" && -x "$xrBin" ]] || return 0
    xrayRoutingLock || { xrayRoutingError 'routing is busy'; return 1; }
    work="$xrRoot/.routing-pending"
    xrayRoutingRestore() {
        local file
        [[ -f "$work/publishing" || -f "$work/published" ]] || return 0
        for file in "$xrRoot/conf/"*.json; do [[ ! -f "$file" ]] || rm -f "$file" || return 1; done
        cp -p "$work/original/"*.json "$xrRoot/conf/" || return 1
        if [[ -f "$work/original-policy.json" ]]; then
            cp -p "$work/original-policy.json" "$xrRoot/routing-policy.json" || return 1
        else rm -f "$xrRoot/routing-policy.json" || return 1; fi
        if [[ -f "$work/routes-to-publish.json" ]]; then
            cp -p "$work/live-state/routes.json" "$s5State/routes.json" || return 1
        fi
        rm -f "$work/publishing" "$work/published"
    }
    xrayRoutingFinish() {
        local failed=false
        trap - EXIT HUP INT TERM
        if [[ "$success" != true && "$published" == true ]]; then
            xrayRoutingRestore || failed=true
            if [[ "$running" == true ]]; then
                handleXray stop transaction staged
                handleXray start transaction staged || failed=true
            fi
        fi
        if [[ "$failed" == true ]]; then xrayRoutingError "rollback failed; backup: $work"
        else rm -rf "$work"; fi
        xrayRoutingUnlock
    }
    trap xrayRoutingFinish EXIT
    trap 'exit 1' HUP INT TERM
    # Recover a journal from an interrupted previous publish before reading its sources.
    if [[ -d "$work" ]]; then
        if ! xrayRoutingRestore; then
            trap - EXIT HUP INT TERM
            xrayRoutingUnlock
            xrayRoutingError "recovery failed; backup: $work"
            return 1
        fi
        if [[ -f "$work/was-running" ]] && ! xrayRoutingRunning; then
            if ! handleXray start transaction staged; then
                trap - EXIT HUP INT TERM
                xrayRoutingUnlock
                xrayRoutingError "service recovery failed; backup: $work"
                return 1
            fi
        fi
        rm -rf "$work" || return 1
    fi
    mkdir -p "$work/original" "$work/xr" "$work/state" || return 1
    cp -p "$xrRoot/conf/"*.json "$work/original/" || return 1
    cp -p "$work/original/"*.json "$work/xr/" || return 1
    if [[ -f "$xrRoot/routing-policy.json" ]]; then
        cp -p "$xrRoot/routing-policy.json" "$work/original-policy.json" || return 1
        cp -p "$xrRoot/routing-policy.json" "$work/xray-policy.json" || return 1
    fi
    xrayRoutingInitPolicy "$work/xray-policy.json" || return 1
    printf '%s\n' '{"rules":[],"default_tag":null,"guard_tags":[]}' >"$work/empty.json"
    case "$mode" in
    keep) ;;
    reset)
        rm -f "$work/xray-policy.json" "$work/xr/"{IPv4_out,IPv6_out,wireguard_out_IPv4,wireguard_out_IPv6}.json || return 1
        rm -f "$work/xr/"{blackhole_ip_out,allow_domain_direct_outbound,VMess-out,vmess-out}.json || return 1
        rm -f "$work/xr/"{02_trojan_TCP_inbounds,06_VLESS_gRPC_inbounds,08_VLESS_vision_gRPC_inbounds}.json || return 1
        printf '%s\n' '{"dns":{"servers":["localhost"]}}' >"$work/xr/11_dns.json" || return 1
        xrayRoutingInitPolicy "$work/xray-policy.json" || return 1
        initXrayRoutingRules "$work/xr/09_routing.json" || return 1
        ;;
    rules)
        socks5OutboundJsonWrite "$work/xray-policy.json" '.mode="rules" | .global_outbound_tag=null' || return 1
        ;;
    *) return 1 ;;
    esac
    if [[ -f "$s5State/outbounds.json" && -f "$s5State/routes.json" ]]; then
        mkdir "$work/live-state" || return 1
        cp -p "$s5State/"*.json "$work/live-state/" || return 1
        socks5OutboundLoad "$work/state" || return 1
        if [[ "$mode" == reset ]]; then
            clearSocks5Routing "$work/state" xray || return 1
        fi
        socks5OutboundValidate "$work/state" || return 1
        socks5OutboundStage "$work" || return 1
        if [[ "$mode" == reset ]]; then
            if jq -e '.version==2' "$work/state/routes.json" >/dev/null; then
                socks5OutboundJsonWrite "$work/state/routes.json" '.rules=.routes | del(.routes)' || return 1
            fi
            cp -p "$work/state/routes.json" "$work/routes-to-publish.json" || return 1
        fi
    else
        if [[ -e "$s5State/outbounds.json" || -e "$s5State/routes.json" ]]; then
            xrayRoutingError 'incomplete SOCKS5 source state'; return 1
        fi
        # Refuse to discard generated SOCKS5 routes if their source state has gone missing.
        if [[ -f "$work/original/zz_socks5_routes.json" ]] && jq -e '
          any(.routing.rules[]?; (.outboundTag // ""|startswith("socks5_")) and
            ((.ruleTag // ""|IN("agent_default","agent_global"))|not))' \
            "$work/original/zz_socks5_routes.json" >/dev/null; then
            xrayRoutingError 'missing SOCKS5 source state'; return 1
        fi
        xrayRoutingCompile "$work/xr" "$work/xray-policy.json" "$work/empty.json" || return 1
    fi
    socks5OutboundSourcesEqual "$xrRoot/conf" "$work/original" || return 1
    [[ ! -d "$work/live-state" ]] || socks5OutboundSourcesEqual "$s5State" "$work/live-state" || return 1
    if [[ -f "$work/original-policy.json" ]]; then
        cmp -s "$work/original-policy.json" "$xrRoot/routing-policy.json" || return 1
    else [[ ! -e "$xrRoot/routing-policy.json" ]] || return 1; fi
    chmod 600 "$work/xray-policy.json" || return 1
    find "$work/xr" -type f -name '*.json' -exec chmod 600 {} + || return 1
    xrayRoutingRunning && running=true
    [[ "$running" != true ]] || touch "$work/was-running" || return 1
    touch "$work/publishing" || return 1
    published=true
    for file in "$xrRoot/conf/"*.json; do
        [[ ! -f "$file" || -f "$work/xr/${file##*/}" ]] || rm -f "$file" || return 1
    done
    for file in "$work/xr/"*.json; do
        name=${file##*/}
        cp -p "$file" "$xrRoot/conf/$name.routing-tmp" && mv -f "$xrRoot/conf/$name.routing-tmp" "$xrRoot/conf/$name" || return 1
    done
    if [[ -f "$work/routes-to-publish.json" ]]; then
        cp -p "$work/routes-to-publish.json" "$s5State/routes.json.routing-tmp" &&
            mv -f "$s5State/routes.json.routing-tmp" "$s5State/routes.json" || return 1
    fi
    cp -p "$work/xray-policy.json" "$xrRoot/routing-policy.json.tmp" &&
        mv -f "$xrRoot/routing-policy.json.tmp" "$xrRoot/routing-policy.json" || return 1
    # Complete configurations may be started; only an incomplete publish is blocked at service startup.
    mv "$work/publishing" "$work/published" || return 1
    if [[ "$restart" == true ]]; then
        if [[ "$running" == true ]]; then handleXray stop transaction staged || return 1; fi
        handleXray start transaction staged || return 1
    fi
    success=true
)

# SOCKS5 outbound state, compiler and transaction. Keep this block in both scripts.
socks5OutboundLanguage() { printf '%s' cn; }

socks5OutboundText() {
    if [[ "$(socks5OutboundLanguage)" == en ]]; then
        printf '%s\n' "$2"
    else printf '%s\n' "$1"; fi
}

socks5OutboundRead() {
    local prompt
    prompt=$(socks5OutboundText "$2" "$3")
    read -r -p "$prompt " "$1"
}

socks5OutboundPaths() {
    s5Root=${socks5OutboundRoot:-/etc/v2ray-agent}
    s5State="$s5Root/socks5"
    s5SB="$s5Root/sing-box/conf/config"
    s5XR="$s5Root/xray/conf"
    s5SBin="$s5Root/sing-box/sing-box"
    s5XBin="$s5Root/xray/xray"
}

# Scan active fragments, regardless of user-chosen filenames. Diagnostics never enter TSV output.
socks5InboundTagList() (
    local core=$1 dir file rows
    socks5OutboundPaths
    case "$core" in sing-box) dir=$s5SB ;; xray) dir=$s5XR ;; *) return 1 ;; esac
    [[ -d "$dir" ]] || return 0
    for file in "$dir"/*.json; do
        [[ -f "$file" && "$file" != "$dir/config.json" ]] || continue
        if rows=$(jq -er --arg core "$core" '
            if .inbounds == null then empty
            elif (.inbounds|type) != "array" then error("invalid inbounds")
            else .inbounds[] | select((.tag|type)=="string" and (.tag|length)>0) |
              [$core,(.type // .protocol // "unknown"),.tag,
               ((.listen // "")|tostring),((.listen_port // .port // "")|tostring)] | @tsv end' "$file" 2>/dev/null); then
            printf '%s\n' "$rows"
        else
            # jq -e also returns 4 for a fragment with no inbounds.
            if ! jq -e '(.inbounds == null) or ((.inbounds|type)=="array")' "$file" >/dev/null 2>&1; then
                socks5OutboundText "跳过无效配置：$file" "Skipping invalid config: $file" >&2
            fi
            [[ -z "$rows" ]] || printf '%s\n' "$rows"
        fi
    done | LC_ALL=C sort -u
)

socks5OutboundCores() {
    socks5OutboundPaths
    [[ ! -x "$s5SBin" || ! -d "$s5SB" ]] || printf '%s\n' sing-box
    [[ ! -x "$s5XBin" || ! -d "$s5XR" ]] || printf '%s\n' xray
    return 0
}

socks5OutboundChooseCore() {
    local cores choice
    cores=$(socks5OutboundCores)
    case "$cores" in
    sing-box | xray) socks5SelectedCore=$cores ;;
    '')
        socks5OutboundText '请先安装核心和入站协议' 'Install a core and inbound first'
        return 1
        ;;
    *)
        socks5OutboundRead choice '选择核心 [1=sing-box, 2=Xray]:' 'Core [1=sing-box, 2=Xray]:' || return 1
        case "$choice" in 1) socks5SelectedCore=sing-box ;; 2) socks5SelectedCore=xray ;; *) return 1 ;; esac
        ;;
    esac
}

socks5OutboundJsonWrite() {
    local file=$1
    shift
    jq "$@" "$file" >"$file.tmp" && chmod 600 "$file.tmp" && mv -f "$file.tmp" "$file"
}

# Disk v2 deliberately has no .routes array: older compilers must fail rather than drop user conditions.
socks5OutboundReadRoutes() {
    jq -e '
      if .version==1 and (.routes|type)=="array" and
         all(.routes[]; (.user_mode // "all")=="all" and ((.user_refs // [])|length)==0) then .
      elif .version==2 and (.rules|type)=="array" and (has("routes")|not) then
        .routes=.rules | del(.rules)
      elif .version==2 and (.routes|type)=="array" and (has("rules")|not) then .
      else error("Unsupported SOCKS5 route format") end |
      . as $state |
      if all(.routes[];
        ((.user_mode // "all")|IN("all","selected")) and
        ((.user_refs // [])|type)=="array" and
        (if (.user_mode // "all")=="selected" then
          . as $route |
          $state.version==2 and (.user_refs|length)>0 and .legacy_rule==null and
          (.inbound_tags|type)=="array" and all(.inbound_tags[];type=="string" and length>0) and
          ((.user_refs|length)==(.user_refs|unique|length)) and
          all(.user_refs[]; (keys|sort)==["inbound_tag","user"] and
            (.inbound_tag|type)=="string" and (.inbound_tag|length)>0 and
            (.user|type)=="string" and (.user|length)>0 and
            (.inbound_tag as $tag | ($route.inbound_tags|length)==0 or ($route.inbound_tags|index($tag))!=null))
         else ((.user_refs // [])|length)==0 end)) then .
      else error("Invalid SOCKS5 user conditions") end' "$1"
}

# Discover the exact runtime authentication name, never the subscription's shortened account key.
socks5OutboundUsers() (
    local core=$1 selected=${2:-[]} dir=${3:-} file records='[]' rows
    socks5OutboundPaths
    if [[ -z "$dir" ]]; then
        case "$core" in sing-box) dir=$s5SB ;; xray) dir=$s5XR ;; *) return 1 ;; esac
    fi
    for file in "$dir/"*.json; do
        [[ -f "$file" && "$file" != "$dir/config.json" ]] || continue
        rows=$(jq -ce --arg core "$core" --argjson selected "$selected" '
          [.inbounds[]? | . as $in |
            select((.tag|type)=="string" and (.tag|length)>0) |
            select(($selected|length)==0 or (.tag as $tag | $selected|index($tag))!=null) |
            (.type // .protocol) as $protocol |
            (if $core=="sing-box" then
               if ($protocol|IN("vless","vmess","trojan","hysteria2","tuic","anytls")) then
                 .users[]? | {user:.name,account:.}
               elif ($protocol|IN("naive","socks","http","mixed")) then
                 .users[]? | {user:.username,account:.}
               else empty end
             else
               if ($protocol|IN("vless","vmess","trojan")) then
                 .settings.clients[]? | {user:.email,account:.}
               elif $protocol=="hysteria" then
                 .settings.users[]? | {user:.email,account:.}
               elif ($protocol|IN("socks","http")) then
                 .settings.accounts[]? | {user:.user,account:.}
               else empty end
             end) |
            select((.user|type)=="string" and (.user|length)>0 and (.user|test("[[:cntrl:]]")|not)) |
            . as $u |
            {inbound_tag:$in.tag,protocol:$protocol,user:.user,
             sensitive:([.account.password,.account.pass,.account.uuid,.account.id,.account.auth] |
               any(.!=null and .==$u.user))} |
            .sensitive=(.sensitive or (.user|test("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")))]' "$file") || return 1
        records=$(jq -cn --argjson old "$records" --argjson rows "$rows" '$old+$rows') || return 1
    done
    # Ambiguous names cannot distinguish two accounts in the same inbound.
    rows=$(jq -r 'group_by([.inbound_tag,.user])[]|select(length>1)|.[0].inbound_tag' <<<"$records") || return 1
    if [[ -n "$rows" ]]; then
        echoContent yellow "$(socks5OutboundText '发现同一入站内重名账号，已从用户选项中排除，请先修正配置' 'Duplicate authentication names in one inbound were excluded; fix the accounts first')" >&2
    fi
    jq 'group_by([.inbound_tag,.user]) | map(select(length==1)|.[0]) |
      sort_by([.inbound_tag,.user]) | to_entries |
      map(.value + {label:(if .value.sensitive then "[account #"+(.key+1|tostring)+"]" else .value.user end)} | del(.sensitive))' <<<"$records"
)

socks5OutboundChooseUsers() {
    local core=$1 tags=$2 defaults=${3:-[]} users choice selected valid defaultLabel row unavailable
    users=$(socks5OutboundUsers "$core" "$tags") || return 1
    selected=$(jq -r --argjson refs "$defaults" '
      [to_entries[]|select({inbound_tag:.value.inbound_tag,user:.value.user} as $u | $refs|index($u))|
        (.key+1|tostring)]|join(",")' <<<"$users") || return 1
    valid=$(jq -nr --argjson refs "$defaults" --argjson users "$users" '
      all($refs[]; . as $r | any($users[]; .inbound_tag==$r.inbound_tag and .user==$r.user))') || return 1
    echo >&2
    echoContent skyBlue "$(socks5OutboundText '选择分流用户:' 'Select routing users:')" >&2
    while IFS= read -r row; do echoContent yellow "$row" >&2; done < <(
        jq -r 'to_entries[]|"\(.key+1). \(.value.label) | \(.value.protocol|ascii_upcase)(\(.value.inbound_tag))"' <<<"$users"
    )
    unavailable=$(socks5InboundTagList "$core" | jq -Rsr --argjson users "$users" --argjson tags "$tags" '
      [split("\n")[]|select(length>0)|split("\t")|{protocol:.[1],tag:.[2]}|
        select(($tags|length)==0 or (.tag as $tag | $tags|index($tag))!=null)|
        select(.tag as $tag | all($users[];.inbound_tag!=$tag))|
        (.protocol|ascii_upcase)+"("+.tag+")"]|unique|join(", ")') || return 1
    if [[ -n "$unavailable" ]]; then
        echoContent yellow "$(socks5OutboundText "以下入站无可选认证用户（无认证、未命名或暂不支持）：$unavailable" "No selectable authentication users (unauthenticated, unnamed, or unsupported): $unavailable")" >&2
    elif [[ "$users" == '[]' ]]; then
        echoContent yellow "$(socks5OutboundText '当前入站未发现可用于分流的认证用户，仅可不限制用户' 'No supported authentication users in these inbounds; only unrestricted users are available')" >&2
    fi
    if [[ "$valid" != true ]]; then
        echoContent yellow "$(socks5OutboundText '原用户不在当前入站范围或已失效，请重新选择；0=明确取消用户限制' 'Previous users are outside this scope or unavailable; reselect, 0=remove restriction')" >&2
        defaultLabel=$(socks5OutboundText '需重新选择' 'reselection required')
    elif [[ -n "$selected" ]]; then
        defaultLabel=$selected
    else defaultLabel=$(socks5OutboundText '不限制用户' 'all users'); fi
    echoContent yellow "$(socks5OutboundText '0.不限制用户' '0.All users')" >&2
    echo
    while true; do
        socks5OutboundRead choice "选择用户编号（逗号多选，默认：${defaultLabel}，回车使用默认）:" "User numbers (comma separated, default: ${defaultLabel}, Enter=default):" || return 1
        if [[ -z "$choice" ]]; then
            [[ "$valid" == true ]] || continue
            choice=${selected:-0}
        fi
        if [[ "$choice" == 0 ]]; then
            printf '%s\n' '{"user_mode":"all","user_refs":[]}'
            return 0
        fi
        if row=$(jq -cn --arg choice "$choice" --argjson users "$users" '
          ($choice|split(",")|map(gsub("^\\s+|\\s+$";""))) as $parts |
          if all($parts[];test("^[0-9]+$")) then ($parts|map(tonumber)) else error("invalid") end |
          if length==0 or any(.[]; .<1 or .>($users|length)) then error("invalid")
          else {user_mode:"selected",user_refs:([.[] as $n|$users[$n-1]|{inbound_tag,user}]|unique)} end' 2>/dev/null); then
            printf '%s\n' "$row"
            return 0
        fi
        echo
        echoContent yellow "$(socks5OutboundText '编号无效，请输入列表中的数字，以逗号分隔' 'Invalid selection; enter listed numbers separated by commas')" >&2
    done
}

# Validate references again during all recompiles, including other menus and candidate inbound edits.
socks5OutboundCheckUsers() {
    local routes=$1 core=$2 dir=${3:-} users stale needed
    needed=$(jq -r --arg core "$core" 'any(.routes[]; .core==$core and (.user_mode // "all")=="selected")' <<<"$routes") || return 1
    [[ "$needed" == true ]] || return 0
    users=$(socks5OutboundUsers "$core" '[]' "$dir") || return 1
    stale=$(jq -nr --argjson routes "$routes" --argjson users "$users" --arg core "$core" '
      $routes.routes[]|select(.core==$core and .user_mode=="selected")|. as $r|
      .user_refs[]|. as $u|select(any($users[];.inbound_tag==$u.inbound_tag and .user==$u.user)|not)|
      $r.id+" ("+$u.inbound_tag+")"') || return 1
    [[ -z "$stale" ]] && return 0
    echoContent yellow "$(socks5OutboundText "用户引用已失效，请先修改或删除相关分流规则：$stale" "User references unavailable; edit or remove routes: $stale")" >&2
    return 1
}

# Block scripted account deletion before the first live file is changed.
socks5OutboundCheckUserRemoval() (
    local core=$1 file=$2 selector=$3 value=$4 routes removed refs
    socks5OutboundPaths
    [[ -f "$s5State/routes.json" ]] || return 0
    routes=$(socks5OutboundReadRoutes "$s5State/routes.json") || return 1
    removed=$(jq -c --arg core "$core" --arg selector "$selector" --arg value "$value" '
      [.inbounds[]? | . as $in |
        (if $core=="xray" then (.settings.clients // .settings.users // []) else (.users // []) end) |
        to_entries[] | select(if $selector=="index" then (.key|tostring)==$value
          else (.value.id==$value or .value.uuid==$value or .value.password==$value or .value.auth==$value) end) |
        {inbound_tag:$in.tag,user:(.value.email // .value.name // .value.username)}]' "$file") || return 1
    refs=$(jq -nr --argjson routes "$routes" --argjson removed "$removed" --arg core "$core" '
      [$routes.routes[]|select(.core==$core and (.user_mode // "all")=="selected")|. as $r|
        .user_refs[]|select(. as $u|any($removed[];.inbound_tag==$u.inbound_tag and .user==$u.user))|$r.id]|unique|join(", ")') || return 1
    [[ -z "$refs" ]] && return 0
    echoContent yellow "$(socks5OutboundText "用户仍被分流规则引用，请先修改或删除规则：$refs" "User is referenced; edit or delete routes first: $refs")" >&2
    return 1
)

# Expand targets as OR while retaining each inbound/authentication pair.
socks5OutboundBuild() {
    local core=$1 state=$2 modern=$3 routes
    routes=$(socks5OutboundReadRoutes "$state/routes.json") || return 1
    socks5OutboundCheckUsers "$routes" "$core" || return 1
    jq -n --slurpfile ns "$state/outbounds.json" --argjson rs "$routes" \
        --arg core "$core" --argjson modern "$modern" '
      def tag($id): first($ns[0].nodes[]|select(.id==$id)) |
          (.core_tags[$core] // ("socks5_"+.id));
      def active: select(.enabled != false);
      def routebase($r):
        (if ($r.user_mode // "all")=="selected" then
           $r.user_refs | group_by(.inbound_tag)[] |
           {tags:[.[0].inbound_tag],users:map(.user)}
         else {tags:$r.inbound_tags,users:[]} end) as $match |
        if $core=="sing-box" then
          {outbound:tag($r.outbound_node)}
          + (if $modern then {action:"route"} else {} end)
          + (if ($match.tags|length)>0 then {inbound:$match.tags} else {} end)
          + (if ($match.users|length)>0 then {auth_user:$match.users} else {} end)
        else
          {type:"field",outboundTag:tag($r.outbound_node)}
          + (if ($match.tags|length)>0 then {inboundTag:$match.tags} else {} end)
          + (if ($match.users|length)>0 then {user:$match.users} else {} end)
        end;
      def settag($s): "socks5_geosite_"+$s;
      def expand($r):
        routebase($r) as $base |
        if $r.legacy_rule != null then [$r.legacy_rule]
        elif $r.scope=="all" then [$base]
        elif $core=="sing-box" then
          [($r.domains // [])[] | . as $d |
            if startswith("full:") then $base+{domain:[$d[5:]]}
            elif startswith("regexp:") then $base+{domain_regex:[$d[7:]]}
            elif startswith("keyword:") then $base+{domain_keyword:[$d[8:]]}
            else $base+{domain_suffix:[($d|sub("^domain:";""))]} end]
          + [($r.rule_sets // [])[] | $base+{rule_set:[settag(.)]}]
          + (if ($r.ip_cidrs // []|length)>0 then [$base+{ip_cidr:$r.ip_cidrs}] else [] end)
        else
          (if ($r.domains // []|length)>0 then
             [$base+{domain:[$r.domains[]|
               if test("^(domain|full|regexp|keyword):") then . else "domain:"+. end]}]
           else [] end)
          + (if ($r.rule_sets // []|length)>0 then [$base+{domain:[$r.rule_sets[]|"geosite:"+.]}] else [] end)
          + (if ($r.ip_cidrs // []|length)>0 then [$base+{ip:$r.ip_cidrs}] else [] end)
        end;
      [ $rs.routes[] | active | select(.core==$core) ] |
      sort_by([.priority, (if .scope=="all" then 1 else 0 end),
        (if (.user_mode // "all")=="selected" then 0 else 1 end),
        (if (.inbound_tags|length)>0 then 0 else 1 end), .id]) as $routes |
      {
        outbounds: [$ns[0].nodes[] | active | . as $node |
          if $core=="sing-box" then
            {type:"socks",tag:tag(.id),server:.server,server_port:.server_port,version:"5"}
            + (if (.username // "")=="" then {} else {username:.username,password:.password} end)
          else
            {protocol:"socks",tag:tag(.id),settings:{servers:[
              {address:.server,port:.server_port}
              + (if (.username // "")=="" then {} else {users:[{user:.username,pass:.password}]} end)]}}
          end],
        rules: [$routes[]|expand(.)[]],
        rule_sets: ([ $routes[]|(.rule_sets // [])[] |
          {tag:settag(.),type:"remote",format:"binary",
           url:("https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set/geosite-"+.+".srs")} ]
          + [ $routes[] | (.legacy_rule_sets // [])[] ] | unique_by(.tag)),
        default_tag: (if $rs.defaults[$core] == null then null else tag($rs.defaults[$core]) end)
      }'
}

# Preserve preprocessing and explicit guards before user routing. Preserve other route order.
socks5OutboundOrder() {
    local core=$1 original=$2 compiled=$3 prefix=${4:-'[]'}
    jq -n --slurpfile original "$original" --slurpfile managed "$compiled" --arg core "$core" --argjson prefix "$prefix" '
      def guard:
        if $core=="sing-box" then
          ((.action // "") | IN("sniff","hijack-dns","resolve","route-options","reject"))
          or (.outbound as $tag | ($managed[0].guard_tags // [] | index($tag))!=null)
          or (.outbound // "" | test("^(block|blackhole(_out)?|socks5_deny)$"))
        else (.outboundTag as $tag | ($managed[0].guard_tags // [] | index($tag))!=null)
          or (.outboundTag // "" | test("^(block|blackhole(_out)?|socks5_deny)$"))
          or ((.inboundTag // []) | any(startswith("dokodemo-in-"))) end;
      ($original[0] // []) as $old |
      [$old[] | select(guard)] + $prefix + $managed[0].rules + [$old[] | select(guard|not)]'
}

# Reorder after sing-box merge, so fragment filename order cannot shadow selected inbounds.
socks5OutboundNormalizeSingBox() {
    local config=$1 compiled=$2 work=$3 guard=${4:-$s5SB/00_socks5_guard.json} original prefix
    original="$work/sb-original-rules.json"
    if [[ -f "$guard" ]]; then
        jq '.route.rules // []' "$guard" >"$work/sb-guard.json" || return 1
    else printf '%s\n' '[]' >"$work/sb-guard.json"; fi
    jq --slurpfile m "$compiled" --slurpfile guard "$work/sb-guard.json" '
      # Merge can flatten singleton lists and omit the default route action.
      def canonical: walk(
        if type=="array" and length==1 then .[0]
        elif type=="object" and has("outbound") and .action=="route" then del(.action)
        else . end);
      (($m[0].rules+$guard[0])|map(canonical)) as $generated |
      [.route.rules[]? | select((canonical as $r | $generated|index($r))==null)]' \
        "$config" >"$original" || return 1
    prefix=$(jq -n --slurpfile m "$compiled" --slurpfile guard "$work/sb-guard.json" '
      # Intersect each managed route with the existing allow condition. Keep the final deny.
      [ $guard[0][] |
        if (.outbound // "")=="01_direct_outbound" and ((.action // "route")=="route") then
          . as $allow |
          ($m[0].rules[] |
            {type:"logical",mode:"and",
             rules:[($allow|del(.action,.outbound)),(.|del(.action,.outbound))],
             outbound:.outbound} + (if .action!=null then {action:.action} else {} end)),
          $allow
        else . end
      ]') || return 1
    socks5OutboundOrder sing-box "$original" "$compiled" "$prefix" >"$work/sb-ordered.json" || return 1
    jq --slurpfile rules "$work/sb-ordered.json" --slurpfile m "$compiled" '
      .route.rules=$rules[0] |
      if $m[0].default_tag!=null then .route.final=$m[0].default_tag
      elif (.route.final // "")=="" then
        # A managed SOCKS5 outbound must not become the implicit default.
        ($m[0].outbounds | map(.tag)) as $managed_tags |
        if (.outbounds[0].tag as $tag | $managed_tags | index($tag))!=null then
          ([.outbounds | to_entries[] |
            select(.value.tag as $tag | ($managed_tags | index($tag))==null)] | first) as $original |
          if $original!=null then
            # sing-box uses the outbound index as its tag when no tag is set.
            .route.final=(if ($original.value.tag // "")!="" then $original.value.tag else ($original.key | tostring) end)
          else
            # Replace the built-in direct fallback, which exists only with no default outbound.
            ([.outbounds[]?.tag, .endpoints[]?.tag]) as $used_tags |
            first(("direct", (range(1; ($used_tags|length)+1) | "socks5_fallback_direct_\(.)")) |
              select(. as $tag | ($used_tags | index($tag))==null)) as $fallback |
            .outbounds+=[{type:"direct",tag:$fallback}] | .route.final=$fallback
          end
        else . end
      else . end |
      if .route.rule_set!=null then .route.rule_set|=unique_by(.tag) else . end' \
        "$config" >"$config.tmp" && mv -f "$config.tmp" "$config"
}

# Validate manifest references, scope, tag existence and complete shadowing before publishing.
socks5OutboundValidate() {
    local state=$1 core tags routes
    routes=$(socks5OutboundReadRoutes "$state/routes.json") || return 1
    jq -en --slurpfile n "$state/outbounds.json" --argjson r "$routes" '
      def strings: type=="array" and all(.[];type=="string" and length>0);
      $n[0] as $ns | $r as $rs |
      ($ns.version==1 and ($rs.version|IN(1,2))) and
      ($ns.nodes|type=="array") and ($rs.routes|type=="array") and
      ($ns.nodes|map(.id)|length== (unique|length)) and
      ($rs.routes|map(.id)|length== (unique|length)) and
      all($ns.nodes[];
        (.id|test("^[a-z0-9][a-z0-9-]*$")) and (.name|type=="string" and length>0) and
        (.server|type=="string" and test("^[^[:space:]/]+$")) and
        (.server_port|type=="number" and floor==. and .>=1 and .<=65535) and
        (.username|type=="string" and length<=255) and (.password|type=="string" and length<=255) and
        ((.username=="")==(.password=="")) and (.enabled|type=="boolean")) and
      # Identical source/target matches cannot silently point to different nodes.
      ([$rs.routes[]|select(.enabled and .legacy_rule==null)|
         [.core,.priority,.scope,(.inbound_tags|sort),(.user_mode // "all"),
          ((.user_refs // [])|sort_by([.inbound_tag,.user])),(.domains|sort),(.rule_sets|sort),(.ip_cidrs|sort)]] |
         length==(unique|length)) and
      all($rs.routes[];
        . as $route |
        (.id|type=="string" and test("^[a-z0-9][a-z0-9-]*$")) and (.enabled|type=="boolean") and
        (.core|IN("sing-box","xray")) and (.scope|IN("all","match","target_only")) and
        (.priority|type=="number" and floor==. and .>=0 and .<=1000000) and
        ((.user_mode // "all")|IN("all","selected")) and
        ((.user_refs // [])|type=="array") and
        (if (.user_mode // "all")=="selected" then
           $rs.version==2 and .legacy_rule==null and (.user_refs|length)>0 and
           all(.user_refs[]; (.inbound_tag|type=="string" and length>0) and (.user|type=="string" and length>0)) and
           ((.user_refs|length)==(.user_refs|unique|length)) and
           all(.user_refs[]; .inbound_tag as $tag | ($route.inbound_tags|length)==0 or ($route.inbound_tags|index($tag))!=null)
         else ((.user_refs // [])|length)==0 end) and
        (.inbound_tags|strings) and (.domains|strings) and (.rule_sets|strings) and (.ip_cidrs|strings) and
        (.outbound_node as $id | any($ns.nodes[]; .id==$id and (.enabled or ($route.enabled|not)))) and
        (if .legacy_rule!=null then true
         elif .scope=="all" then ((.inbound_tags|length)>0 or .user_mode=="selected") and
           ((.domains+.rule_sets+.ip_cidrs)|length)==0
         elif .scope=="match" then ((.inbound_tags|length)>0 or .user_mode=="selected") and ((.domains+.rule_sets+.ip_cidrs)|length)>0
         else (.inbound_tags|length)==0 and ((.domains+.rule_sets+.ip_cidrs)|length)>0 end)) and
      all(($rs.defaults // {})|to_entries[];
        .value==null or (.value as $id|any($ns.nodes[];.id==$id and .enabled))) and
      # Reject provably shadowed rules, considering the inbound/user pairs as one source condition.
      (def rank: [.priority,(if .scope=="all" then 1 else 0 end),
         (if (.user_mode // "all")=="selected" then 0 else 1 end),
         (if (.inbound_tags|length)>0 then 0 else 1 end),.id];
       def covers($a;$b):
         if ($b.user_mode // "all")=="selected" then
           all($b.user_refs[]; . as $u |
             if ($a.user_mode // "all")=="selected" then any($a.user_refs[];.==$u)
             else ($a.inbound_tags|length)==0 or ($a.inbound_tags|index($u.inbound_tag))!=null end)
         elif ($a.user_mode // "all")=="selected" then false
         elif ($a.inbound_tags|length)==0 then true
         elif ($b.inbound_tags|length)==0 then false
         else all($b.inbound_tags[]; . as $tag | ($a.inbound_tags|index($tag))!=null) end;
       all($rs.routes[]|select(.enabled and .scope=="all" and .legacy_rule==null); . as $a |
         all($rs.routes[]|select(.enabled and .core==$a.core and .id!=$a.id and .legacy_rule==null); . as $b |
           (covers($a;$b) and (($a|rank)<($b|rank)))|not)))
      ' >/dev/null 2>&1 || {
        socks5OutboundText '节点、规则引用或优先级冲突，未保存' 'Invalid node, reference, or conflicting rule priority; nothing saved' >&2
        return 1
    }
    for core in sing-box xray; do
        socks5OutboundCheckUsers "$routes" "$core" || return 1
        tags=$(socks5InboundTagList "$core" | cut -f3 | jq -Rsc 'split("\n")|map(select(length>0))') || return 1
        jq -e --arg core "$core" --argjson tags "$tags" '
          all(.routes[]|select(.core==$core and .enabled and .legacy_rule==null);
            all(.inbound_tags[]; . as $tag | ($tags|index($tag))!=null))' <<<"$routes" >/dev/null || {
            socks5OutboundText "入站 tag 已变化，请先修改或禁用 $core 的旧规则" "Inbound tags changed; edit or disable stale $core rules first" >&2
            return 1
        }
    done
}

# Read state into a private working directory. Import old nodes and raw rules without broadening them.
socks5OutboundLoad() {
    local state=$1 core dir old node id tags routes rule file defaultTag index=0
    mkdir -p "$state" || return 1
    if [[ -f "$s5State/outbounds.json" || -f "$s5State/routes.json" ]]; then
        cp -p "$s5State/outbounds.json" "$state/outbounds.json" &&
            socks5OutboundReadRoutes "$s5State/routes.json" >"$state/routes.json"
        return $?
    fi
    printf '%s\n' '{"version":1,"nodes":[]}' >"$state/outbounds.json"
    printf '%s\n' '{"version":1,"routes":[],"defaults":{"sing-box":null,"xray":null}}' >"$state/routes.json"
    for core in sing-box xray; do
        [[ "$core" == sing-box ]] && dir=$s5SB || dir=$s5XR
        old="$dir/socks5_outbound.json"
        [[ -f "$old" ]] || continue
        id="legacy-$core"
        if [[ "$core" == sing-box ]]; then
            node=$(jq -e --arg id "$id" --arg core "$core" '
              .outbounds[]|select(.tag=="socks5_outbound" and .type=="socks")|
              {id:$id,name:("Imported "+$core),server:.server,server_port:.server_port,
               username:(.username // ""),password:(.password // ""),version:"5",enabled:true,
               core_tags:{($core):.tag},legacy:true}' "$old") || return 1
            routes='[]'
            tags='[]'
            for file in "$dir"/*.json; do
                [[ -f "$file" ]] || continue
                routes=$(jq -c --argjson previous "$routes" \
                    '$previous+[.route.rules[]?|select(.outbound=="socks5_outbound")]' "$file") || return 1
                tags=$(jq -c --argjson previous "$tags" \
                    '$previous+(.route.rule_set // [])|unique_by(.tag)' "$file") || return 1
            done
            "$s5SBin" merge "$state/legacy-merged.tmp" -C "$dir" -D "$s5Root/sing-box/conf" >/dev/null 2>&1 || return 1
            defaultTag=$(jq -r '.route.final // .outbounds[0].tag // ""' "$state/legacy-merged.tmp") || return 1
            rm -f "$state/legacy-merged.tmp"
        else
            node=$(jq -e --arg id "$id" --arg core "$core" '
              .outbounds[]|select(.tag=="socks5_outbound" and .protocol=="socks")|
              {id:$id,name:("Imported "+$core),server:.settings.servers[0].address,
               server_port:.settings.servers[0].port,version:"5",
               username:(.settings.servers[0].users[0].user // ""),
               password:(.settings.servers[0].users[0].pass // ""),
               enabled:true,core_tags:{($core):.tag},legacy:true}' "$old") || return 1
            routes='[]'
            tags='[]'
            for file in "$dir"/*.json; do
                [[ -f "$file" ]] || continue
                routes=$(jq -c --argjson previous "$routes" \
                    '$previous+[.routing.rules[]?|select(.outboundTag=="socks5_outbound")]' "$file") || return 1
            done
            "$s5XBin" run -dump -confdir "$dir" >"$state/legacy-merged.tmp" 2>/dev/null || return 1
            defaultTag=$(jq -r '.outbounds[0].tag // ""' "$state/legacy-merged.tmp") || return 1
            rm -f "$state/legacy-merged.tmp"
        fi
        socks5OutboundJsonWrite "$state/outbounds.json" --argjson node "$node" '.nodes+=[$node]' || return 1
        while IFS= read -r rule; do
            index=$((index + 1))
            socks5OutboundJsonWrite "$state/routes.json" --arg id "legacy-$core-$index" \
                --arg core "$core" --arg node "$id" --argjson rule "$rule" --argjson sets "$tags" '
              .routes += [{id:$id,core:$core,scope:"target_only",inbound_tags:[],
                domains:[],rule_sets:[],ip_cidrs:[],outbound_node:$node,priority:100,
                enabled:true,legacy_rule:$rule,legacy_rule_sets:$sets}]' || return 1
        done < <(jq -c '.[]' <<<"$routes")
        # Import the actual implicit/explicit default, rather than inferring it from absent rules.
        if [[ "$defaultTag" == socks5_outbound ]]; then
            socks5OutboundJsonWrite "$state/routes.json" --arg core "$core" --arg node "$id" \
                '.defaults[$core]=$node' || return 1
        fi
    done
}

socks5OutboundModern() {
    local version major minor
    version=$("$s5SBin" version 2>/dev/null | sed -nE 's/^sing-box version ([0-9]+)\.([0-9]+).*/\1 \2/p')
    [[ "$version" =~ ^[0-9]+\ [0-9]+$ ]] || return 1
    read -r major minor <<<"$version"
    if ((major > 1 || minor >= 11)); then
        printf '%s' true
    elif ((major == 1 && minor >= 8)); then
        printf '%s' false
    else return 1; fi
}

# Compile copied core directories. Never modify active fragments while validation is pending.
socks5OutboundStage() {
    local work=$1 uninstall=${2:-false} state="$1/state" core dir compiled file modern=true
    for core in sing-box xray; do
        [[ "$core" == sing-box ]] && dir="$work/sb" || dir="$work/xr"
        [[ -d "$dir" ]] || continue
        if [[ "$core" == sing-box ]]; then modern=$(socks5OutboundModern) || return 1; fi
        compiled="$work/$core-compiled.json"
        socks5OutboundBuild "$core" "$state" "$modern" >"$compiled" || return 1
        if [[ "$uninstall" == true ]]; then
            rm -f "$dir/zz_socks5_outbounds_tail.json" "$dir/zz_socks5_routes.json" || return 1
        fi
        jq -s '[.[]|.outbounds[]?|select(.type=="block" or .protocol=="blackhole")|.tag]' \
            "$dir/"*.json >"$work/guard-tags.json" || return 1
        socks5OutboundJsonWrite "$compiled" --slurpfile tags "$work/guard-tags.json" '.guard_tags=$tags[0]' || return 1
        # Only remove legacy files once they have been imported.
        if jq -es --arg core "$core" 'any(.[].nodes[]; .legacy==true and .core_tags[$core]=="socks5_outbound")' "$state/outbounds.json" "$work/before/outbounds.json" >/dev/null; then
            rm -f "$dir/socks5_outbound.json"
            if [[ "$core" == sing-box ]]; then
                rm -f "$dir/socks5_01_outbound_route.json"
                for file in "$dir"/*.json; do
                    [[ -f "$file" ]] || continue
                    socks5OutboundJsonWrite "$file" '
                      if .route.rules!=null then .route.rules|=map(select(.outbound!="socks5_outbound")) else . end |
                      if .route.final=="socks5_outbound" then del(.route.final) else . end' || return 1
                done
            else
                for file in "$dir"/*.json; do
                    [[ -f "$file" ]] || continue
                    socks5OutboundJsonWrite "$file" '
                      if .routing.rules!=null then .routing.rules|=map(select(.outboundTag!="socks5_outbound")) else . end' || return 1
                done
            fi
        fi
        # Refuse to overwrite a manually managed outbound with the same tag.
        jq '.outbounds|map(.tag)' "$compiled" >"$work/new-tags.json" || return 1
        for file in "$dir"/*.json; do
            [[ -f "$file" && "$file" != "$dir/zz_socks5_outbounds_tail.json" ]] || continue
            jq -e --slurpfile tags "$work/new-tags.json" '
              all(.outbounds[]?; .tag as $tag | ($tags[0]|index($tag))==null)' "$file" >/dev/null || return 1
            jq -e --slurpfile m "$compiled" '
              all(.route.rule_set[]?; . as $old | all($m[0].rule_sets[]; .tag!=$old.tag or .==$old))' \
                "$file" >/dev/null || return 1
        done
        if [[ "$uninstall" == false ]]; then
            # "tail" is required for Xray to preserve the pre-existing implicit default outbound.
            jq '{outbounds:.outbounds}' "$compiled" >"$dir/zz_socks5_outbounds_tail.json" || return 1
            chmod 600 "$dir/zz_socks5_outbounds_tail.json"
            if ! jq -es 'any(.[]; (.outbounds // []|length)>0 or (.endpoints // []|length)>0)' "$dir/"*.json >/dev/null; then
                if [[ "$core" == sing-box ]]; then
                    printf '%s\n' '{"outbounds":[{"type":"direct","tag":"socks5_fallback_direct"}]}' >"$dir/zz_socks5_outbounds_tail.json"
                else
                    printf '%s\n' '{"outbounds":[{"protocol":"freedom","tag":"socks5_fallback_direct"}]}' >"$dir/zz_socks5_outbounds_tail.json"
                fi
            fi
        fi
        if [[ "$core" == sing-box ]]; then
            if [[ "$uninstall" == false ]]; then
                jq '{route:{rules:.rules,rule_set:.rule_sets}} |
                  if .route.rule_set==[] then del(.route.rule_set) else . end' "$compiled" >"$dir/zz_socks5_routes.json" || return 1
            fi
            "$s5SBin" merge "$work/sing-box.json" -C "$dir" -D "$s5Root/sing-box/conf" >"$work/check.log" 2>&1 || return 1
            socks5OutboundNormalizeSingBox "$work/sing-box.json" "$compiled" "$work" "$dir/00_socks5_guard.json" || return 1
            "$s5SBin" check -c "$work/sing-box.json" -D "$s5Root/sing-box/conf" >"$work/check.log" 2>&1 || return 1
        else
            if [[ ! -f "$work/xray-policy.json" && -f "$s5Root/xray/routing-policy.json" ]]; then
                cp -p "$s5Root/xray/routing-policy.json" "$work/xray-policy.json" || return 1
            fi
            xrayRoutingInitPolicy "$work/xray-policy.json" || return 1
            xrayRoutingCompile "$dir" "$work/xray-policy.json" "$compiled" || return 1
        fi
    done
}

socks5OutboundSourcesEqual() {
    local live=$1 snapshot=$2 file name
    for file in "$live/"*.json "$snapshot/"*.json; do
        [[ -f "$file" ]] || continue
        name=${file##*/}
        cmp -s "$live/$name" "$snapshot/$name" || return 1
    done
}

# Stage configuration changes before publishing. Rollback restores only files the transaction touched.
socks5OutboundTransaction() (
    umask 077
    socks5OutboundPaths
    xrayRoutingPaths
    local callback=$1 xrLocked=false uninstall=false
    shift
    [[ "$callback" != socks5OutboundEmpty ]] || uninstall=true
    mkdir -p "$s5Root" || return 1
    # Serialize disk writes where flock is available. The directory stays in place during uninstall.
    if command -v flock >/dev/null 2>&1; then
        exec 9<"$s5Root" && flock 9 || return 1
    fi
    rm -rf -- "$s5State/.lock" || return 1
    local -a runningCores=()
    if [[ -d "$xrRoot/conf" ]]; then
        xrayRoutingLock || { xrayRoutingError 'routing is busy'; return 1; }
        xrLocked=true
        if [[ -d "$xrRoot/.routing-pending" ]]; then
            xrayRoutingUnlock
            xrayRoutingError 'interrupted routing publish: recover the pending transaction first'
            return 1
        fi
    fi
    # Cover failures before the transaction's full cleanup trap is installed.
    trap '[[ "$xrLocked" != true ]] || xrayRoutingUnlock' EXIT
    mkdir -p "$s5State" || return 1
    local work purge= success=false published=false rollbackFailed=false path rel group src dst old core
    local -a changed=() cores=()
    work=$(mktemp -d "$s5State/.transaction.XXXXXX") || return 1
    socks5OutboundFinish() {
        local i
        trap - EXIT HUP INT TERM
        if [[ -n "$purge" && ( "$success" == true || -d "$purge/state" ) ]]; then
            rm -rf "$purge"
            [[ "$xrLocked" != true ]] || xrayRoutingUnlock
            return
        fi
        if [[ "$success" != true && "$published" == true ]]; then
            for ((i = ${#changed[@]} - 1; i >= 0; i--)); do
                if [[ -f "$work/backup/$i" ]]; then
                    cp -p "$work/backup/$i" "${changed[i]}" || rollbackFailed=true
                else rm -f "${changed[i]}" || rollbackFailed=true; fi
            done
            if [[ ${#runningCores[@]} -gt 0 ]]; then
                reloadCore transaction "${runningCores[@]}" 9<&- || rollbackFailed=true
            fi
            socks5OutboundText '操作失败，已恢复修改前配置' 'Operation failed; previous configuration restored' >&2
        fi
        if [[ "$rollbackFailed" == true ]]; then
            socks5OutboundText "自动恢复失败，备份保留于 $work" "Rollback failed; backup retained at $work" >&2
        else rm -rf "$work"; fi
        [[ -z "$purge" ]] || rmdir "$purge"
        [[ "$xrLocked" != true ]] || xrayRoutingUnlock
    }
    trap socks5OutboundFinish EXIT
    trap 'exit 1' HUP INT TERM
    mkdir -p "$work/state" "$work/before" "$work/backup" "$work/live-state" || return 1
    for path in "$s5State/"*.json; do
        [[ ! -f "$path" ]] || cp -p "$path" "$work/live-state/" || return 1
    done
    if [[ "$uninstall" == false ]]; then
        socks5OutboundLoad "$work/state" || return 1
    fi
    cp -p "$work/state/"*.json "$work/before/" 2>/dev/null || true
    if [[ -x "$s5SBin" && -d "$s5SB" ]]; then
        mkdir "$work/sb" "$work/sb-before" || return 1
        cp -p "$s5SB/"*.json "$work/sb/" || return 1
        cp -p "$s5SB/"*.json "$work/sb-before/" || return 1
        cores+=(sing-box)
    fi
    if [[ -x "$s5XBin" && -d "$s5XR" && "$xrLocked" == true ]]; then
        mkdir "$work/xr" "$work/xr-before" || return 1
        cp -p "$s5XR/"*.json "$work/xr/" || return 1
        cp -p "$s5XR/"*.json "$work/xr-before/" || return 1
        cores+=(xray)
    fi
    if [[ -f "$s5Root/xray/routing-policy.json" ]]; then
        cp -p "$s5Root/xray/routing-policy.json" "$work/policy-before.json" || return 1
    fi
    [[ ${#cores[@]} -gt 0 || "$uninstall" == true ]] || return 1
    for core in "${cores[@]}"; do
        if [[ "$core" == xray ]]; then
            xrayRoutingRunning && runningCores+=(xray)
        elif pgrep -f "^${s5SBin} run" >/dev/null 2>&1; then runningCores+=(sing-box); fi
    done
    if [[ "$callback" == socks5OutboundSetDefault && -z "$2" ]] &&
        jq -e --arg core "$1" '.defaults[$core]==null' "$work/state/routes.json" >/dev/null; then
        echoContent yellow "$(socks5OutboundText '未设置 SOCKS5 默认出站' 'No SOCKS5 default outbound is set')"
        return 0
    fi
    "$callback" "$work/state" "$@" || return 1
    socks5OutboundValidate "$work/state" || return 1
    local route=null
    case "$callback" in
    socks5OutboundEditNode) route=${3:-null} ;;
    socks5OutboundSaveRoute) route=$1 ;;
    esac
    socks5OutboundStage "$work" "$uninstall" || {
        socks5OutboundText '核心配置校验失败，未修改现有配置' 'Core configuration validation failed; live files were not changed' >&2
        return 1
    }
    # Abort if another task changed the inputs during staging.
    [[ ! -d "$work/sb-before" ]] || socks5OutboundSourcesEqual "$s5SB" "$work/sb-before" || return 1
    [[ ! -d "$work/xr-before" ]] || socks5OutboundSourcesEqual "$s5XR" "$work/xr-before" || return 1
    socks5OutboundSourcesEqual "$s5State" "$work/live-state" || return 1
    if [[ -f "$work/policy-before.json" ]]; then
        cmp -s "$work/policy-before.json" "$s5Root/xray/routing-policy.json" || return 1
    else [[ ! -f "$s5Root/xray/routing-policy.json" ]] || return 1; fi
    if jq -e '.version==2' "$work/state/routes.json" >/dev/null; then
        socks5OutboundJsonWrite "$work/state/routes.json" '.rules=.routes | del(.routes)' || return 1
    fi
    published=true
    for group in state sb xr; do
        [[ -d "$work/$group" ]] || continue
        case "$group" in state) dst=$s5State ;; sb) dst=$s5SB ;; xr) dst=$s5XR ;; esac
        # Include removals as well as additions; back up each destination before publishing.
        for path in "$work/$group/"*.json "$dst/"*.json; do
            [[ -f "$path" ]] || continue
            rel=${path##*/}
            src="$work/$group/$rel"
            old="$dst/$rel"
            [[ ! -f "$src" || ! -f "$old" ]] || ! cmp -s "$src" "$old" || continue
            local seen=false item
            for item in "${changed[@]}"; do [[ "$item" != "$old" ]] || seen=true; done
            [[ "$seen" == false ]] || continue
            [[ ! -f "$old" ]] || cp -p "$old" "$work/backup/${#changed[@]}" || return 1
            changed+=("$old")
            if [[ -f "$src" ]]; then
                cp "$src" "$old.socks5-tmp" && chmod 600 "$old.socks5-tmp" && mv -f "$old.socks5-tmp" "$old" || return 1
            else rm -f "$old" || return 1; fi
        done
    done
    if [[ -f "$work/xray-policy.json" ]]; then
        path="$s5Root/xray/routing-policy.json"
        [[ ! -f "$path" ]] || cp -p "$path" "$work/backup/${#changed[@]}" || return 1
        changed+=("$path")
        cp -p "$work/xray-policy.json" "$path.tmp" && mv -f "$path.tmp" "$path" || return 1
    fi
    # The sing-box merged file is also part of the rollback set.
    if [[ -f "$work/sing-box.json" ]]; then
        path="$s5Root/sing-box/conf/config.json"
        [[ ! -f "$path" ]] || cp -p "$path" "$work/backup/${#changed[@]}" || return 1
        changed+=("$path")
        if [[ " ${runningCores[*]} " != *" sing-box "* ]]; then
            cp "$work/sing-box.json" "$path.socks5-tmp" && chmod 600 "$path.socks5-tmp" &&
                mv -f "$path.socks5-tmp" "$path" || return 1
        fi
    fi
    if [[ ${#runningCores[@]} -gt 0 ]]; then
        reloadCore transaction "${runningCores[@]}" 9<&- || return 1
    fi
    if [[ "$uninstall" == true ]]; then
        rm -f "$s5SB/"*.socks5-tmp "$s5XR/"*.socks5-tmp "$s5Root/sing-box/conf/config.json.socks5-tmp" || return 1
        purge=$(mktemp -d "$s5Root/.socks5-uninstall.XXXXXX") || return 1
        mv "$s5State" "$purge/state" || return 1
        success=true
        rm -rf "$purge" || return 1
    else
        local backup
        backup="$s5State/backup/$(date +%Y%m%d-%H%M%S)-$RANDOM"
        mkdir -p "$backup" || return 1
        for path in "$work/backup/"*; do
            [[ ! -f "$path" ]] || cp -p "$path" "$backup/" || return 1
        done
        printf '%s\n' "${changed[@]}" >"$backup/paths" || return 1
    fi
    success=true
    # Report completion only after publishing and restarting the affected cores.
    local completedCN completedEN
    case "$callback" in
    socks5OutboundEditNode)
        if [[ "${2:-false}" == true ]]; then
            if [[ "$route" != null ]]; then
                completedCN='落地机和分流规则修改完成'
                completedEN='Node and route updated'
            else
                completedCN='节点修改完成'
                completedEN='Node update completed'
            fi
        elif [[ "$route" != null ]]; then
            completedCN='落地机和分流规则添加完成'
            completedEN='Node and route added'
        else
            completedCN='落地机添加完成'
            completedEN='Node added'
        fi
        ;;
    socks5OutboundSaveRoute)
        if [[ "${2:-false}" == true ]]; then
            completedCN='分流规则修改完成'
            completedEN='Route update completed'
        else
            completedCN='分流规则添加完成'
            completedEN='Route added'
        fi
        ;;
    socks5OutboundDelete)
        if [[ "$1" == node ]]; then
            completedCN='节点删除完成'
            completedEN='Node deleted'
        else
            completedCN='分流规则删除完成'
            completedEN='Route deleted'
        fi
        ;;
    socks5OutboundSetDefault)
        if [[ -n "$2" ]]; then
            completedCN='全局默认出站设置完成'
            completedEN='Global default outbound set'
        else
            completedCN='原默认出站恢复完成'
            completedEN='Previous default outbound restored'
        fi
        ;;
    socks5OutboundEmpty)
        completedCN='SOCKS5 出站和规则卸载完成'
        completedEN='SOCKS5 outbounds and routes removed'
        ;;
    socks5OutboundToggle)
        completedCN='节点或规则状态修改完成'
        completedEN='Node or route status updated'
        ;;
    *) return 0 ;;
    esac
    echoContent green " ---> $(socks5OutboundText "$completedCN" "$completedEN")"
    if [[ "$callback" == socks5OutboundEditNode && "${2:-false}" != true && "$route" == null ]]; then
        echoContent yellow "$(socks5OutboundText '请选择「3.添加规则」启用分流，此处选择的入站和账号会作为规则的默认选项。' 'Select 3.Add route to enable routing. Your inbound and user selections will be used by default.')"
    fi
    echo
)

socks5OutboundSaveNode() {
    local state=$1 node=$2 id
    id=$(jq -r '.id' <<<"$node") || return 1
    socks5OutboundJsonWrite "$state/outbounds.json" --arg id "$id" --argjson node "$node" \
        '.nodes=([.nodes[]|select(.id!=$id)]+[$node])'
}

socks5OutboundSaveRoute() {
    local state=$1 route=$2 editing=${3:-false} id old
    id=$(jq -r '.id' <<<"$route") || return 1
    if [[ "$editing" == true ]]; then
        old=$(jq -ec --arg id "$id" '.routes[]|select(.id==$id)' "$state/routes.json") || return 1
        route=$(jq --argjson old "$old" '.enabled=$old.enabled' <<<"$route") || return 1
    fi
    socks5OutboundJsonWrite "$state/routes.json" --arg id "$id" --argjson route "$route" \
        '.routes=([.routes[]|select(.id!=$id)]+[$route]) |
       if $route.user_mode=="selected" then .version=2 else . end'
}

socks5OutboundSetDefault() {
    local state=$1 core=$2 node=$3
    socks5OutboundJsonWrite "$state/routes.json" --arg core "$core" --arg node "$node" \
        '.defaults[$core]=(if $node=="" then null else $node end)'
}

socks5OutboundDelete() {
    local state=$1 kind=$2 id=$3
    if [[ "$kind" == node ]]; then
        jq -e --arg id "$id" 'any(.nodes[];.id==$id)' "$state/outbounds.json" >/dev/null || return 1
        # Never implicitly cascade: a referenced node must be rebound first.
        jq -e --arg id "$id" 'all(.routes[];.outbound_node!=$id) and all(.defaults[];.!=$id)' "$state/routes.json" >/dev/null || {
            socks5OutboundText '节点仍被规则或默认出站引用，请先改绑' 'Node is still referenced by routes or a default; rebind them first' >&2
            return 1
        }
        socks5OutboundJsonWrite "$state/outbounds.json" --arg id "$id" '.nodes|=map(select(.id!=$id))'
    else
        jq -e --arg id "$id" 'any(.routes[];.id==$id)' "$state/routes.json" >/dev/null || return 1
        socks5OutboundJsonWrite "$state/routes.json" --arg id "$id" '.routes|=map(select(.id!=$id))'
    fi
}

socks5OutboundToggle() {
    local state=$1 kind=$2 id=$3 file field
    if [[ "$kind" == node ]]; then
        file="$state/outbounds.json"
        field=nodes
    else
        file="$state/routes.json"
        field=routes
    fi
    jq -e --arg id "$id" --arg field "$field" 'any(.[$field][];.id==$id)' "$file" >/dev/null || return 1
    socks5OutboundJsonWrite "$file" --arg id "$id" --arg field "$field" \
        '.[$field]|=map(if .id==$id then .enabled=(.enabled|not) else . end)'
}

socks5OutboundEmpty() {
    local state=$1
    printf '%s\n' '{"version":1,"nodes":[]}' >"$state/outbounds.json"
    printf '%s\n' '{"version":1,"routes":[],"defaults":{"sing-box":null,"xray":null}}' >"$state/routes.json"
}

# Empty manifests left by uninstall do not mean an outbound is installed.
socks5OutboundInstalled() (
    umask 077
    socks5OutboundPaths
    local temp
    temp=$(mktemp -d) || return 2
    trap 'rm -rf "$temp"' EXIT
    if ! socks5OutboundLoad "$temp" || ! jq -e '.nodes|type=="array"' "$temp/outbounds.json" >/dev/null 2>&1; then
        echoContent yellow "$(socks5OutboundText 'SOCKS5 出站配置读取失败，请检查配置' 'Unable to read SOCKS5 outbound configuration; check the configuration')" >&2
        echo >&2
        return 2
    fi
    jq -e '.nodes|length>0' "$temp/outbounds.json" >/dev/null
)

socks5OutboundRequireInstalled() {
    local status
    socks5OutboundInstalled && return 0
    status=$?
    if [[ "$status" == 1 ]]; then
        echoContent yellow "$(socks5OutboundText '未安装 SOCKS5 出站，请先添加落地机' 'SOCKS5 outbound is not installed; add a node first')"
        echo
    fi
    return "$status"
}

# Keep internal IDs in the snapshot for number selection, never in the display text.
socks5OutboundDisplayData() (
    umask 077
    socks5OutboundPaths
    local temp core users='[]' discovered
    temp=$(mktemp -d) || return 1
    trap 'rm -rf "$temp"' EXIT
    socks5OutboundLoad "$temp" || return 1
    for core in sing-box xray; do
        socks5InboundTagList "$core" || return 1
    done >"$temp/inbounds.tsv"
    jq -Rn '[inputs|select(length>0)|split("\t")|{core:.[0],protocol:.[1],tag:.[2]}]' \
        "$temp/inbounds.tsv" >"$temp/inbounds.json" || return 1
    for core in sing-box xray; do
        discovered=$(socks5OutboundUsers "$core") || return 1
        users=$(jq -cn --arg core "$core" --argjson old "$users" --argjson rows "$discovered" '$old+[$rows[]|.+{core:$core}]') || return 1
    done
    jq -n --argjson users "$users" --arg lang "$(socks5OutboundLanguage)" \
        --slurpfile ns "$temp/outbounds.json" --slurpfile rs "$temp/routes.json" \
        --slurpfile ins "$temp/inbounds.json" '
      def text($cn;$en): if $lang=="en" then $en else $cn end;
      def inbound($core;$tags):
        [$tags[] as $tag |
          (first($ins[0][]|select(.core==$core and .tag==$tag)) // null) as $in |
          if $in==null then $tag else ($in.protocol|ascii_upcase)+"("+$tag+")" end] |
        if length==0 then text("所有入站";"All inbounds") else join(", ") end;
      def user_label($core;$ref):
        first($users[]|select(.core==$core and .inbound_tag==$ref.inbound_tag and .user==$ref.user)|.label)
        // text("[账号已失效]";"[unavailable account]");
      def source:
        . as $r |
        if (.user_mode // "all")=="selected" then
          (.user_refs|group_by(.inbound_tag)|map(
            inbound($r.core;[.[0].inbound_tag])+" | "+text("用户:";"Users:")+
            (map(user_label($r.core;.))|join(", ")))|join("; "))
        else inbound(.core;(.inbound_tags // []))+" | "+text("用户:全部";"Users:all") end;
      def node_name($id): first($ns[0].nodes[]|select(.id==$id)|.name) // text("未知落地机";"Unknown node");
      def state: if .enabled==false then text(" | 已禁用";" | Disabled") else "" end;
      def targets:
        ((.domains // []) + ((.rule_sets // [])|map("geosite:"+.)) + (.ip_cidrs // []))|join(", ");
      {
        nodes: [$ns[0].nodes[]|
          {id:.id,enabled:(.enabled!=false),text:(text("名称:";"Name:")+.name+" | "+
            (if (.server|contains(":")) then "["+.server+"]" else .server end)+":"+(.server_port|tostring)+
            " | "+(if .user_mode=="selected" then (. + {core:.inbound_core}|source)
                     else inbound(.inbound_core;(.inbound_tags // [])) end)+state)}],
        routes: [$rs[0].routes[]|
          {id:.id,outbound_node:.outbound_node,text:((if .legacy_rule!=null then text("已有规则";"Existing rule")
            elif .scope=="all" then text("全部转发";"Forward all traffic")
            elif .scope=="match" or (.user_mode // "all")=="selected" then text("目标匹配";"Match targets")
            else text("目标匹配（所有入站）";"Match targets (all inbounds)") end)+" | "+
            (source)+
            " → "+node_name(.outbound_node)+
            (if .scope!="all" and (targets|length)>0 then " | "+targets else "" end)+
            text(" | 优先级:";" | Priority:")+(.priority|tostring)+state)}],
        defaults: [$rs[0].defaults // {}|to_entries[]|select(.value!=null)|
          .key+" | "+text("全部转发";"Forward all traffic")+" → "+node_name(.value)]
      }'
)

socks5OutboundView() {
    local data row
    data=$(socks5OutboundDisplayData) || return 1
    if ! jq -e '.nodes|length>0' <<<"$data" >/dev/null; then
        echoContent yellow "$(socks5OutboundText '未安装 SOCKS5 出站，请先添加落地机' 'SOCKS5 outbound is not installed; add a node first')"
        echo
        return 1
    fi
    echo
    echoContent skyBlue "$(socks5OutboundText '落地机:' 'Nodes:')"
    while IFS= read -r row; do echoContent green "$row"; done < <(jq -r '.nodes|to_entries[]|"\(.key+1). \(.value.text)"' <<<"$data")
    echo
    echoContent skyBlue "$(socks5OutboundText '分流规则:' 'Routing rules:')"
    if jq -e '(.routes|length)+(.defaults|length)>0' <<<"$data" >/dev/null; then
        while IFS= read -r row; do echoContent green "$row"; done < <(jq -r '(.routes|to_entries[]|"\(.key+1). \(.value.text)"),(.defaults[]|.)' <<<"$data")
    else
        echoContent green "$(socks5OutboundText '暂无分流规则' 'No routing rules')"
    fi
    echo
}

# Return a selected snapshot item as JSON. Display goes to stderr for command substitution.
# Status 2 means back/cancel; default mode uses 0 to restore the original outbound.
socks5OutboundChooseItem() {
    local kind=$1 mode=${2:-manage} node=${3:-} data items choice row selected
    data=$(socks5OutboundDisplayData) || return 1
    items=$(jq -c --arg kind "$kind" --arg mode "$mode" --arg node "$node" '
      .[$kind] |
      if $mode=="enabled" or $mode=="default" then map(select(.enabled))
      elif $mode=="node" then map(select(.outbound_node==$node))
      else . end' <<<"$data") || return 1
    if [[ "$mode" == node ]] && ! jq -e 'length>0' <<<"$items" >/dev/null; then
        return 2
    fi
    echo >&2
    if [[ "$kind" == nodes ]]; then
        echoContent skyBlue "$(socks5OutboundText '落地机:' 'Nodes:')" >&2
    else
        echoContent skyBlue "$(socks5OutboundText '分流规则:' 'Routing rules:')" >&2
    fi
    if ! jq -e 'length>0' <<<"$items" >/dev/null; then
        if [[ "$kind" == nodes ]]; then
            echoContent yellow "$(socks5OutboundText '暂无可用落地机，请先添加落地机' 'No available nodes; add a node first')" >&2
            if [[ "$mode" != default ]]; then
                echo >&2
                return 2
            fi
        else
            echoContent green "$(socks5OutboundText '暂无分流规则' 'No routing rules')" >&2
        fi
    else
        while IFS= read -r row; do echoContent green "$row" >&2; done < <(jq -r 'to_entries[]|"\(.key+1). \(.value.text)"' <<<"$items")
    fi
    echo >&2
    if [[ "$mode" == default ]]; then
        echoContent yellow "$(socks5OutboundText '0.恢复原默认出站  回车返回' '0.Restore previous default  Enter to go back')" >&2
    elif [[ "$mode" == node ]]; then
        echoContent yellow "$(socks5OutboundText '选择要更新入站和账号的规则（0=仅修改落地机，回车返回）' 'Choose a rule to update (0=edit node only, Enter=go back)')" >&2
    elif [[ "$kind" == routes ]] && ! jq -e 'length>0' <<<"$items" >/dev/null; then
        echoContent yellow "$(socks5OutboundText '1.添加规则  0.返回' '1.Add route  0.Back')" >&2
    else
        echoContent yellow "$(socks5OutboundText '0.返回' '0.Back')" >&2
    fi
    while true; do
        socks5OutboundRead choice '选择编号:' 'Select number:' || return 2
        if [[ "$kind" == routes && "$choice" == 1 ]] && ! jq -e 'length>0' <<<"$items" >/dev/null; then
            printf '{"action":"add"}\n'
            return 0
        fi
        if [[ ( "$mode" == default || "$mode" == node ) && "$choice" == 0 ]]; then
            printf '{"id":""}\n'
            return 0
        fi
        [[ -n "$choice" && "$choice" != 0 ]] || return 2
        if selected=$(jq -ce --arg choice "$choice" '
          if ($choice|test("^[0-9]+$")) then ($choice|tonumber) as $n |
            if $n>=1 and $n<=length then .[$n-1] else empty end else empty end' <<<"$items"); then
            printf '%s\n' "$selected"
            return 0
        fi
        echoContent yellow "$(socks5OutboundText '编号无效，请重新输入' 'Invalid number; try again')" >&2
    done
}

socks5OutboundManage() {
    local kind=$1 selected id choice status confirm
    while true; do
        if selected=$(socks5OutboundChooseItem "$kind"); then
            :
        else
            status=$?
            [[ "$status" == 2 ]] && return 0
            return 1
        fi
        if [[ "$(jq -r '.action // ""' <<<"$selected")" == add ]]; then
            socks5OutboundInputRoute '' || return 1
            continue
        fi
        id=$(jq -r '.id' <<<"$selected") || return 1
        echo
        echoContent green "$(socks5OutboundText '已选:' 'Selected:') $(jq -r '.text' <<<"$selected")"
        echo
        if [[ "$kind" == nodes ]]; then
            echoContent yellow "$(socks5OutboundText '1.编辑  2.删除  3.测试  0.返回' '1.Edit  2.Delete  3.Test  0.Back')"
        else
            echoContent yellow "$(socks5OutboundText '1.编辑  2.删除  0.返回' '1.Edit  2.Delete  0.Back')"
        fi
        socks5OutboundRead choice '请选择:' 'Select:' || return 0
        case "$choice" in
        1)
            if [[ "$kind" == nodes ]]; then
                socks5OutboundInputNode "$id" || return 1
            else socks5OutboundInputRoute "$id" || return 1; fi
            ;;
        2)
            socks5OutboundRead confirm '确认删除？[y/n]:' 'Confirm deletion? [y/n]:' || return 0
            if [[ "$confirm" == y || "$confirm" == Y ]]; then
                if [[ "$kind" == nodes ]]; then
                    socks5OutboundTransaction socks5OutboundDelete node "$id" || return 1
                else socks5OutboundTransaction socks5OutboundDelete route "$id" || return 1; fi
                socks5OutboundInstalled && continue
                status=$?
                [[ "$status" == 1 ]] && return 0
                return 1
            fi
            ;;
        3)
            [[ "$kind" == nodes ]] || continue
            socks5OutboundTestNode "$id" || return 1
            ;;
        0 | '') continue ;;
        *) echoContent yellow "$(socks5OutboundText '编号无效，请重新输入' 'Invalid number; try again')" ;;
        esac
    done
}

socks5OutboundMoreMenu() {
    local choice selected status confirm node
    while true; do
        echo
        echoContent skyBlue "$(socks5OutboundText '更多操作:' 'More actions:')"
        echoContent yellow "$(socks5OutboundText '1.设置默认出站  2.卸载全部出站  0.返回' '1.Set default outbound  2.Uninstall all outbounds  0.Back')"
        socks5OutboundRead choice '请选择:' 'Select:' || return 0
        case "$choice" in
        1)
            socks5OutboundRequireInstalled || continue
            socks5OutboundChooseCore || return 1
            if selected=$(socks5OutboundChooseItem nodes default); then
                :
            else
                status=$?
                [[ "$status" == 2 ]] && continue
                return 1
            fi
            node=$(jq -r '.id' <<<"$selected") || return 1
            socks5OutboundTransaction socks5OutboundSetDefault "$socks5SelectedCore" "$node" || return 1
            ;;
        2)
            socks5OutboundRead confirm '卸载全部出站并清除规则、备份和残留锁？[y/n]:' \
                'Uninstall all outbounds and remove rules, backups, and stale locks? [y/n]:' || return 0
            if [[ "$confirm" == y || "$confirm" == Y ]]; then
                socks5OutboundTransaction socks5OutboundEmpty || return 1
                return 0
            fi
            ;;
        0 | '') return 0 ;;
        *) echoContent yellow "$(socks5OutboundText '编号无效，请重新输入' 'Invalid number; try again')" ;;
        esac
    done
}

socks5OutboundChooseTags() {
    local core=$1 default=${2:-[]} rows count selected choice tags row defaultLabel
    rows=$(socks5InboundTagList "$core") || return 1
    tags=$(jq -Rn '[inputs|select(length>0)|split("\t")|{protocol:.[1],tag:.[2]}]|unique_by(.tag)' <<<"$rows") || return 1
    count=$(jq 'length' <<<"$tags") || return 1
    if ((count == 0)); then
        echoContent yellow "$(socks5OutboundText '未发现可用入站 Tag' 'No inbound tags found')" >&2
        return 1
    fi
    # Callers capture stdout as JSON. Keep all display output on stderr.
    echo >&2
    echoContent skyBlue "$(socks5OutboundText '绑定入站节点:' 'Bind inbound nodes:')" >&2
    while IFS= read -r row; do
        echoContent yellow "$row" >&2
    done < <(jq -r 'to_entries[]|"\(.key+1). \(.value.protocol|ascii_upcase)(\(.value.tag))"' <<<"$tags")
    if [[ "$default" == all ]]; then
        selected=$(jq -r '[range(1;length+1)|tostring]|join(",")' <<<"$tags") || return 1
    else
        selected=$(jq -r --argjson defaults "$default" '[to_entries[]|select(.value.tag as $tag|$defaults|index($tag))|(.key+1|tostring)]|join(",")' <<<"$tags") || return 1
        selected=${selected:-0}
    fi
    echoContent yellow "$(socks5OutboundText '不绑定时，分流规则对当前核心的所有入站生效' 'Without a binding, routing rules apply to all inbounds of the selected core')" >&2
    echo
    if [[ "$selected" == 0 ]]; then
        defaultLabel=$(socks5OutboundText '不绑定' 'unbound')
    else
        defaultLabel=$selected
    fi
    while true; do
        socks5OutboundRead choice "选择入站编号（逗号多选，默认：${defaultLabel}，回车使用默认，0=不绑定）:" "Inbound numbers (comma separated, default: ${defaultLabel}, Enter=default, 0=unbound):" || return 1
        choice=${choice:-$selected}
        if [[ "$choice" == 0 ]]; then
            printf '[]\n'
            return 0
        fi
        if rows=$(jq -cn --arg choice "$choice" --argjson tags "$tags" '
          ($choice|split(",")|map(gsub("^[[:space:]]+|[[:space:]]+$";""))) as $parts |
          if all($parts[]; test("^[0-9]+$")) then ($parts|map(tonumber)) else error("invalid selection") end |
          if any(.[]; .<1 or .>($tags|length)) then error("invalid selection")
          else [.[] as $id|$tags[$id-1].tag]|unique end' 2>/dev/null); then
            printf '%s\n' "$rows"
            return 0
        fi
        echoContent yellow "$(socks5OutboundText '编号无效，请输入列表中的数字，以逗号分隔' 'Invalid selection; enter listed numbers separated by commas')" >&2
    done
}

# Treat pasted JSON strictly as data, and reject malformed input before any transaction.
socks5OutboundParseNode() {
    jq -ecs '
      if length != 1 or (.[0]|type) != "object" then error("invalid node") else .[0] end |
      {server:.server,server_port:.server_port,username:(.username // ""),password:(.password // "")} |
      if (.server|type=="string" and test("^[^[:space:]/]+$")) and
         (.server_port|type=="number" and floor==. and .>=1 and .<=65535) and
         (.username|type=="string" and length<=255 and (test("[[:cntrl:]]")|not)) and
         (.password|type=="string" and length<=255 and (test("[[:cntrl:]]")|not)) and
         ((.username=="")==(.password==""))
      then . else error("invalid node") end' 2>/dev/null
}

socks5OutboundInputNode() {
    echo
    local id=$1 name server port user pass='' node connection core tags users
    local defaults='[]' userDefaults='[]' old temp routes route=null selected status editing=false
    socks5OutboundRead name '落地机名称:' 'Node name:' || return 1
    while true; do
        socks5OutboundRead server '地址（IPv4/IPv6/域名，或粘贴入站的单行 JSON）:' 'Address (IPv4/IPv6/domain, or paste inbound single-line JSON):' || return 1
        if [[ "$server" =~ ^[[:space:]]*\{ ]]; then
            if ! connection=$(socks5OutboundParseNode <<<"$server"); then
                socks5OutboundText '节点信息无效，请重新粘贴完整的单行 JSON' 'Invalid node; paste the complete single-line JSON again' >&2
                continue
            fi
            server=$(jq -r '.server' <<<"$connection") || return 1
            port=$(jq -r '.server_port' <<<"$connection") || return 1
            user=$(jq -r '.username' <<<"$connection") || return 1
            pass=$(jq -r '.password' <<<"$connection") || return 1
        else
            socks5OutboundRead port '端口:' 'Port:' || return 1
            socks5OutboundRead user '用户名（空=无认证）:' 'Username (blank=no authentication):' || return 1
            if [[ -n "$user" ]]; then
                local prompt
                prompt=$(socks5OutboundText '密码:' 'Password:')
                read -r -p "$prompt " pass || return 1
            fi
        fi
        break
    done
    [[ "$port" =~ ^[0-9]{1,5}$ ]] && ((10#$port >= 1 && 10#$port <= 65535)) || return 1
    port=$((10#$port))
    socks5OutboundChooseCore || return 1
    core=$socks5SelectedCore
    if [[ -n "$id" ]]; then
        socks5OutboundPaths
        temp=$(mktemp -d) || return 1
        socks5OutboundLoad "$temp" || {
            rm -rf "$temp"
            return 1
        }
        old=$(jq -ec --arg id "$id" '.nodes[]|select(.id==$id)' "$temp/outbounds.json") || {
            rm -rf "$temp"
            return 1
        }
        routes=$(jq -c --arg id "$id" '[.routes[] | select(.outbound_node==$id)]' "$temp/routes.json") || {
            rm -rf "$temp"
            return 1
        }
        rm -rf "$temp"
        case "$(jq 'length' <<<"$routes")" in
        0) ;;
        1) route=$(jq -c '.[0]' <<<"$routes") || return 1 ;;
        *)
            if selected=$(socks5OutboundChooseItem routes node "$id"); then
                selected=$(jq -er '.id' <<<"$selected") || return 1
                if [[ -n "$selected" ]]; then
                    route=$(jq -ec --arg id "$selected" '.[]|select(.id==$id)' <<<"$routes") || return 1
                fi
            else
                status=$?
                [[ "$status" == 2 ]] && return 0
                return 1
            fi
            ;;
        esac
        if [[ "$(jq -r '.inbound_core' <<<"$old")" == "$core" ]]; then
            defaults=$(jq -c '.inbound_tags // []' <<<"$old") || return 1
            userDefaults=$(jq -c '.user_refs // []' <<<"$old") || return 1
        fi
    fi
    tags=$(socks5OutboundChooseTags "$core" "$defaults") || return 1
    users=$(socks5OutboundChooseUsers "$core" "$tags" "$userDefaults") || return 1
    if [[ -n "$id" ]]; then
        editing=true
    else
        id="node-$(date +%s)-$RANDOM"
        route=$(socks5OutboundReadRoute "$core" "$id" "$tags" "$users" '' true) || return 1
    fi
    node=$(jq -n --arg id "$id" --arg name "$name" --arg server "$server" --arg core "$core" --argjson port "$port" \
        --arg user "$user" --arg pass "$pass" --argjson tags "$tags" --argjson users "$users" '
      {id:$id,name:$name,server:$server,server_port:$port,version:"5",username:$user,password:$pass,inbound_tags:$tags,inbound_core:$core,
       core_tags:{"sing-box":("socks5_"+$id),xray:("socks5_"+$id)},enabled:true}+$users') || return 1
    # Existing node tags must remain stable when credentials or display names change.
    socks5OutboundTransaction socks5OutboundEditNode "$node" "$editing" "$route"
}

socks5OutboundEditNode() {
    local state=$1 node=$2 editing=${3:-false} route=${4:-null} old
    old=$(jq --arg id "$(jq -r '.id' <<<"$node")" 'first(.nodes[]|select(.id==$id)) // null' "$state/outbounds.json") || return 1
    [[ "$editing" == false || "$old" != null ]] || return 1
    if [[ "$old" != null ]]; then
        node=$(jq --argjson old "$old" '.core_tags=$old.core_tags | .legacy=($old.legacy // false) | .enabled=$old.enabled' <<<"$node") || return 1
    fi
    local defaults core
    core=$(jq -r '.inbound_core' <<<"$node") || return 1
    defaults=$(jq -cn --argjson node "$node" '{routes:[$node+{core:$node.inbound_core}]}') || return 1
    socks5OutboundCheckUsers "$defaults" "$core" || return 1
    socks5OutboundSaveNode "$state" "$node" || return 1
    if [[ "$route" == null ]]; then
        return 0
    fi
    if [[ "$editing" == true ]]; then
        # Keep the selected rule's targets, priority and enabled state.
        jq -e --argjson route "$route" --argjson node "$node" \
            'any(.routes[]; .==$route and .outbound_node==$node.id)' "$state/routes.json" >/dev/null || {
            socks5OutboundText '分流规则已变更，请重新选择后保存' 'The route changed. Select it again before saving.' >&2
            return 1
        }
        route=$(jq -c --argjson node "$node" '
          .core=$node.inbound_core | .inbound_tags=$node.inbound_tags |
          .user_mode=$node.user_mode | .user_refs=$node.user_refs |
          (($node.inbound_tags|length)>0 or $node.user_mode=="selected") as $hasSource |
          if .scope=="all" then .
          elif $hasSource then .scope="match"
          else .scope="target_only" end' <<<"$route") || return 1
        if jq -e '.scope=="all" and .inbound_tags==[] and .user_mode=="all"' <<<"$route" >/dev/null; then
            socks5OutboundText '全部转发规则需要选择至少一个入站或账号' 'An all-traffic route requires at least one inbound or account' >&2
            return 1
        fi
    fi
    socks5OutboundSaveRoute "$state" "$route" "$editing"
}

socks5OutboundParseTargets() {
    local csv=$1 core=$2 item domains='[]' sets='[]' ips='[]' catalog
    socks5OutboundPaths
    while IFS= read -r item; do
        item=$(printf '%s' "$item" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        [[ -n "$item" ]] || continue
        case "$item" in
        geosite:* | rule-set:*)
            item=${item#*:}
            [[ "$item" =~ ^[a-zA-Z0-9_@.!-]+$ ]] || return 1
            sets=$(jq --arg item "$item" '.+[$item]|unique' <<<"$sets") || return 1
            ;;
        domain:* | full:* | regexp:* | keyword:*)
            domains=$(jq --arg item "$item" '.+[$item]|unique' <<<"$domains") || return 1
            ;;
        *:* | */*)
            ips=$(jq --arg item "$item" '.+[$item]|unique' <<<"$ips") || return 1
            ;;
        *)
            if [[ "$item" =~ ^[0-9]+(\.[0-9]+){3}$ ]]; then
                ips=$(jq --arg item "$item" '.+[$item]|unique' <<<"$ips") || return 1
            elif [[ "$item" == *.* ]]; then
                domains=$(jq --arg item "$item" '.+[$item]|unique' <<<"$domains") || return 1
            else
                # Preserve the existing short geosite-name interaction, without hardcoded catalogs.
                catalog=$(getDLCGeositeName "$item" "$s5Root/$core" 2>/dev/null) || return 1
                [[ -n "$catalog" ]] || {
                    socks5OutboundText "规则集不存在，请使用 geosite:名称 或域名：$item" "Unknown rule set; use geosite:name or a domain: $item" >&2
                    return 1
                }
                sets=$(jq --arg item "$catalog" '.+[$item]|unique' <<<"$sets") || return 1
            fi
            ;;
        esac
    done < <(printf '%s\n' "$csv" | tr ',' '\n')
    jq -n --argjson domains "$domains" --argjson sets "$sets" --argjson ips "$ips" \
        '{domains:$domains,rule_sets:$sets,ip_cidrs:$ips}'
}

socks5OutboundInputRoute() {
    local id=$1 tags node route defaults temp selected status old='null' users userDefaults='[]' editing=false
    if selected=$(socks5OutboundChooseItem nodes enabled); then
        :
    else
        status=$?
        [[ "$status" == 2 ]] && return 0
        return 1
    fi
    node=$(jq -r '.id' <<<"$selected") || return 1
    socks5OutboundChooseCore || return 1
    socks5OutboundPaths
    temp=$(mktemp -d) || return 1
    socks5OutboundLoad "$temp" || {
        rm -rf "$temp"
        return 1
    }
    if [[ -n "$id" ]]; then
        old=$(jq -ec --arg id "$id" '.routes[]|select(.id==$id)' "$temp/routes.json") || {
            rm -rf "$temp"
            return 1
        }
        userDefaults=$(jq -c '.user_refs // []' <<<"$old") || {
            rm -rf "$temp"
            return 1
        }
    fi
    defaults=$(jq -er --arg id "$node" --arg core "$socks5SelectedCore" '
      first(.nodes[]|select(.id==$id and .enabled)) |
      if .==null then error("unknown node")
      elif .inbound_core==$core then ((.inbound_tags // [])|tojson) else "[]" end' "$temp/outbounds.json") || {
        rm -rf "$temp"
        return 1
    }
    if [[ "$old" == null ]]; then
        userDefaults=$(jq -c --arg id "$node" --arg core "$socks5SelectedCore" '
          first(.nodes[]|select(.id==$id)) |
          if .inbound_core==$core then (.user_refs // []) else [] end' "$temp/outbounds.json") || {
            rm -rf "$temp"
            return 1
        }
    fi
    rm -rf "$temp"
    if [[ "$old" != null && "$(jq -r '.core' <<<"$old")" == "$socks5SelectedCore" ]]; then
        defaults=$(jq -c '.inbound_tags // []' <<<"$old") || return 1
    elif [[ "$old" != null && "$userDefaults" != '[]' ]]; then
        echoContent yellow "$(socks5OutboundText '此规则含用户条件，修改核心前请先在原核心取消用户限制' 'This rule has user conditions; remove them in the original core before switching cores')"
        return 1
    fi
    tags=$(socks5OutboundChooseTags "$socks5SelectedCore" "$defaults") || return 1
    users=$(socks5OutboundChooseUsers "$socks5SelectedCore" "$tags" "$userDefaults") || return 1
    route=$(socks5OutboundReadRoute "$socks5SelectedCore" "$node" "$tags" "$users" "$id") || return 1
    if [[ -n "$id" ]]; then editing=true; fi
    socks5OutboundTransaction socks5OutboundSaveRoute "$route" "$editing"
}

socks5OutboundReadRoute() {
    local core=$1 node=$2 tags=$3 users=$4 id=$5 addingNode=${6:-false}
    local scope=target_only choice targets='' priority
    if jq -en --argjson tags "$tags" --argjson users "$users" \
        '($tags|length)>0 or $users.user_mode=="selected"' >/dev/null; then
        scope=match
    fi
    if [[ "$addingNode" == true ]]; then
        if [[ "$scope" == match ]]; then
            socks5OutboundRead choice '分流范围 [1=全部转发（默认）, 2=目标匹配, 0=仅添加落地机]:' \
                'Scope [1=all traffic (default), 2=match targets, 0=add node only]:' || return 1
            choice=${choice:-1}
        else
            socks5OutboundRead choice '分流范围 [2=目标匹配（默认）, 0=仅添加落地机]:' \
                'Scope [2=match targets (default), 0=add node only]:' || return 1
            choice=${choice:-2}
        fi
    elif [[ "$scope" == match ]]; then
        socks5OutboundRead choice '分流范围 [1=全部转发, 2=目标匹配]:' 'Scope [1=all traffic, 2=match targets]:' || return 1
    else choice=2; fi
    case "$choice" in
    1) [[ "$scope" == match ]] || return 1; scope=all ;;
    2) ;;
    0) [[ "$addingNode" == true ]] || return 1; printf '%s\n' null; return 0 ;;
    *) return 1 ;;
    esac
    if [[ "$scope" != all ]]; then
        socks5OutboundRead targets '域名/geosite:名称/IP/CIDR（逗号分隔）:' 'Domains/geosite:name/IP/CIDR (comma separated):' || return 1
        [[ -n "$targets" ]] || return 1
    fi
    socks5OutboundRead priority '优先级 [默认100，数字越小越优先]:' 'Priority [100; smaller first]:' || return 1
    priority=${priority:-100}
    [[ "$priority" =~ ^[0-9]{1,7}$ ]] || return 1
    priority=$((10#$priority))
    targets=$(socks5OutboundParseTargets "$targets" "$core") || return 1
    id=${id:-route-$(date +%s)-$RANDOM}
    jq -n --arg id "$id" --arg core "$core" --arg scope "$scope" \
        --argjson tags "$tags" --argjson target "$targets" --argjson users "$users" --arg node "$node" --argjson priority "$priority" '
      {id:$id,core:$core,scope:$scope,inbound_tags:$tags,outbound_node:$node,priority:$priority,enabled:true}+$target+$users'
}

socks5OutboundTestNode() (
    set -o pipefail
    umask 077
    socks5OutboundPaths
    local id=$1 temp node address result exitIP
    temp=$(mktemp -d) || return 1
    trap 'rm -rf "$temp"' EXIT
    socks5OutboundLoad "$temp" || return 1
    node=$(jq -ec --arg id "$id" '.nodes[]|select(.id==$id)' "$temp/outbounds.json") || return 1
    # curl config keeps credentials out of argv. Reject line breaks; quote config strings using jq.
    jq -e '[.server,.username,.password]|all(.[];test("[\\r\\n]")|not)' <<<"$node" >/dev/null || return 1
    address=$(jq -r '.server|if contains(":") then "["+.+"]" else . end' <<<"$node")
    jq -nr --arg addr "$address:$(jq -r .server_port <<<"$node")" --argjson node "$node" '
      "socks5-hostname = "+($addr|@json),
      (if $node.username!="" then "proxy-user = "+(($node.username+":"+$node.password)|@json) else empty end),
      "url = \"https://www.cloudflare.com/cdn-cgi/trace\"",
      "connect-timeout = 10","max-time = 15","silent","show-error","fail"' >"$temp/curl.conf" || return 1
    result=$(curl --config "$temp/curl.conf") || return 1
    exitIP=$(sed -n 's/^ip=//p' <<<"$result")
    [[ -n "$exitIP" ]] || return 1
    echoContent green "$(socks5OutboundText '出口 IP:' 'Exit IP:') $exitIP"
    echoContent green " ---> $(socks5OutboundText '节点测试完成' 'Node test completed')"
    echo
)

socks5OutboundRoutingMenu() {
    local choice status
    socks5OutboundPaths
    while true; do
        echo
        echoContent skyBlue "$(socks5OutboundText ' ---> SOCKS5 出站' 'SOCKS5 outbound')"
        echo
        if socks5OutboundInstalled; then
            echoContent yellow "$(socks5OutboundText '1.添加落地机  2.查看配置  3.添加规则' '1.Add node  2.View configuration  3.Add route')"
            echoContent yellow "$(socks5OutboundText '4.节点管理    5.规则管理  6.更多操作' '4.Manage nodes  5.Manage routes  6.More actions')"
        else
            status=$?
            if [[ "$status" == 1 ]]; then
                echoContent yellow "$(socks5OutboundText '1.添加落地机' '1.Add node')"
            fi
            if [[ -d "$s5State" ]]; then
                echoContent yellow "$(socks5OutboundText '6.更多操作' '6.More actions')"
            fi
        fi
        echoContent yellow "$(socks5OutboundText '0.返回' '0.Back')"
        socks5OutboundRead choice '请选择:' 'Select:' || return 0
        case "$choice" in
        2 | 3 | 4 | 5) socks5OutboundRequireInstalled || continue ;;
        6) [[ -d "$s5State" ]] || continue ;;
        esac
        case "$choice" in
        1) socks5OutboundInputNode '' ;;
        2) socks5OutboundView ;;
        3) socks5OutboundInputRoute '' ;;
        4) socks5OutboundManage nodes ;;
        5) socks5OutboundManage routes ;;
        6) socks5OutboundMoreMenu ;;
        0 | '') return 0 ;;
        *)
            echoContent yellow "$(socks5OutboundText '编号无效，请重新输入' 'Invalid number; try again')"
            continue
            ;;
        esac
        [[ $? == 0 ]] || socks5OutboundText '操作未完成，现有配置已保留' 'Operation did not complete; existing configuration preserved' >&2
    done
}

setSocks5Outbound() { socks5OutboundInputNode ''; }
setSocks5OutboundRouting() { socks5OutboundInputRoute ''; }
# Keep generated routes current when other script menus change routing fragments.
socks5OutboundPrepareSingBoxMerged() (
    local config=$1 work=$2 candidate=${3:-} modern routes
    socks5OutboundPaths
    candidate=${candidate:-$s5SB}
    [[ -f "$s5State/outbounds.json" && -f "$s5State/routes.json" ]] || return 0
    routes=$(socks5OutboundReadRoutes "$s5State/routes.json") || return 1
    socks5OutboundCheckUsers "$routes" sing-box "$candidate" || return 1
    modern=$(socks5OutboundModern) || return 1
    socks5OutboundBuild sing-box "$s5State" "$modern" >"$work/sing-box-compiled.json" || return 1
    socks5OutboundJsonWrite "$work/sing-box-compiled.json" --slurpfile cfg "$config" \
        '.guard_tags=[$cfg[0].outbounds[]?|select(.type=="block")|.tag]' || return 1
    socks5OutboundNormalizeSingBox "$config" "$work/sing-box-compiled.json" "$work" "$candidate/00_socks5_guard.json"
)

socks5OutboundRefreshXray() {
    xrayRoutingApply keep false
}
# End SOCKS5 outbound implementation

# socks5 分流规则
showSingBoxRoutingRules() {
    if [[ -n "${singBoxConfigPath}" ]]; then
        if [[ -f "${singBoxConfigPath}$1.json" ]]; then
            jq .route.rules "${singBoxConfigPath}$1.json"
        elif [[ "$1" == "socks5_01_outbound_route" && -f "${singBoxConfigPath}socks5_outbound.json" ]]; then
            echoContent yellow "已安装 sing-box socks5全局出站分流"
            echoContent yellow "\n出站分流配置："
            echoContent skyBlue "$(jq .outbounds[0] ${singBoxConfigPath}socks5_outbound.json)"
        elif [[ "$1" == "socks5_02_inbound_route" && -f "${singBoxConfigPath}20_socks5_inbounds.json" ]]; then
            echoContent yellow "已安装 sing-box socks5全局入站分流"
            echoContent yellow "\n出站分流配置："
            echoContent skyBlue "$(jq .outbounds[0] ${singBoxConfigPath}socks5_outbound.json)"
        fi
    fi
}

# xray内核分流规则
showXrayRoutingRules() {
    if [[ "${coreInstallType}" == "1" ]]; then
        if [[ -f "${configPath}09_routing.json" ]]; then
            jq ".routing.rules[]|select(.outboundTag==\"$1\")" "${configPath}09_routing.json"

            echoContent yellow "\n已安装 xray-core socks5全局出站分流"
            echoContent yellow "\n出站分流配置："
            echoContent skyBlue "$(jq .outbounds[0].settings.servers[0] ${configPath}socks5_outbound.json)"

        elif [[ "$1" == "socks5_outbound" && -f "${configPath}socks5_outbound.json" ]]; then
            echoContent yellow "\n已安装 xray-core socks5全局出站分流"
            echoContent yellow "\n出站分流配置："
            echoContent skyBlue "$(jq .outbounds[0].settings.servers[0] ${configPath}socks5_outbound.json)"
        fi
    fi
}

# 卸载Socks5分流
removeSocks5Routing() {
    echoContent skyBlue "\n功能 1/1 : 卸载Socks5分流"
    echoContent red "\n=============================================================="

    echoContent yellow "1.卸载Socks5出站"
    echoContent yellow "2.卸载Socks5入站"
    echoContent yellow "3.卸载全部"
    read -r -p "请选择:" unInstallSocks5RoutingStatus
    if [[ "${unInstallSocks5RoutingStatus}" == "2" ]]; then
        if [[ ! -f /etc/v2ray-agent/sing-box/conf/config/00_socks5_guard.json ]]; then
            echoContent red " ---> 未安装本版本 SOCKS5 入站"
            return 1
        fi
        commitSocks5Inbound remove || return 1
        readInstallType
        readInstallProtocolType
        echoContent green " ---> SOCKS5 入站已卸载"
        return 0
    fi
    if [[ "${unInstallSocks5RoutingStatus}" == "3" && -f /etc/v2ray-agent/sing-box/conf/config/00_socks5_guard.json ]]; then
        socks5OutboundTransaction socks5OutboundEmpty || return 1
        commitSocks5Inbound remove || return 1
        readInstallType
        readInstallProtocolType
        # Outbound was removed before inbound so an empty core is never restarted.
        return 0
    fi
    if [[ "${unInstallSocks5RoutingStatus}" == "1" ]]; then
        socks5OutboundTransaction socks5OutboundEmpty || return 1
        return 0
    elif [[ "${unInstallSocks5RoutingStatus}" == "3" ]]; then
        socks5OutboundTransaction socks5OutboundEmpty || return 1
        if [[ "${coreInstallType}" == "1" ]]; then
            removeXrayOutbound socks5_outbound
            unInstallRouting socks5_outbound outboundTag
            rm -f /etc/v2ray-agent/xray/conf/zz_socks5_routes.json /etc/v2ray-agent/xray/conf/zz_socks5_outbounds_tail.json
            addXrayOutbound z_direct_outbound
        fi

        if [[ -n "${singBoxConfigPath}" ]]; then
            removeSingBoxConfig socks5_outbound
            removeSingBoxConfig socks5_01_outbound_route
            removeSingBoxConfig 20_socks5_inbounds
            removeSingBoxConfig socks5_02_inbound_route
            removeSingBoxConfig sniff_socks5_inbound
            removeSingBoxConfig "strategy_ipv4_only_socks5_inbound"
            removeSingBoxConfig "strategy_ipv6_only_socks5_inbound"

            addSingBoxOutbound 01_direct_outbound
        fi

        handleSingBox stop
    else
        echoContent red " ---> 选择错误"
        return 1
    fi
    echoContent green " ---> 卸载完毕"
    reloadCore
}
# 初始化sing-box rule配置
initSingBoxRules() {
    local domainRules=[]
    local ruleSet=[]
    while read -r line; do
        local normalizedLine=
        normalizedLine=$(echo "${line}" | tr '[:upper:]' '[:lower:]' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        if isDomainFormat "${normalizedLine}"; then
            local escapedDomain=
            escapedDomain=${normalizedLine//./\\.}
            domainRules=$(echo "${domainRules}" | jq -r --arg reg ".*${escapedDomain}.*" '. += [$reg]')
        else
            local matchedRuleName
            matchedRuleName=$(getDLCGeositeName "${normalizedLine}" "/etc/v2ray-agent/sing-box")

            if [[ -n "${matchedRuleName}" ]]; then
                ruleSet=$(echo "${ruleSet}" | jq -r ". += [{\"tag\":\"${matchedRuleName}_$2\",\"type\":\"remote\",\"format\":\"binary\",\"url\":\"https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set/geosite-${matchedRuleName}.srs\",\"http_client\":\"rule_set_http\"}]")
            else
                domainRules=$(echo "${domainRules}" | jq -r --arg reg "^([a-zA-Z0-9_-]+\\.)*${normalizedLine//./\\.}" '. += [$reg]')
            fi
        fi
    done < <(echo "$1" | tr ',' '\n' | grep -v '^$' | sort -n | uniq | paste -sd ',' | tr ',' '\n')
    echo "{ \"domainRules\":${domainRules},\"ruleSet\":${ruleSet}}"
}

# 设置sniff routing规则
setSniffRouting() {
    initSingBoxLocalDNSConfig

    cat <<EOF >"/etc/v2ray-agent/sing-box/conf/config/sniff.json"
{
    "route":{
        "default_domain_resolver": "local",
        "rules":[
          {
            "action": "sniff",
            "timeout": "1s"
          },
          {
            "protocol": "dns",
            "action": "hijack-dns"
          }
        ]
    }
}
EOF
}

# 设置sniff routing规则
setStrategyRouting() {
    local tag=$1
    local strategy=$2
    cat <<EOF >"/etc/v2ray-agent/sing-box/conf/config/strategy_${strategy}_${tag}.json"
{
    "route":{
        "rules":[
          {
            "inbound": "${tag}",
            "action": "resolve",
            "strategy": "${strategy}"
          }
        ]
    }
}
EOF
}
# socks5 出站
# 设置VMess+WS+TLS【仅出站】
setVMessWSRoutingOutbounds() {
    read -r -p "请输入VMess+WS+TLS的地址:" setVMessWSTLSAddress
    echoContent red "=============================================================="
    echoContent yellow "录入示例:netflix,openai\n"
    read -r -p "请按照上面示例录入域名:" domainList

    if [[ -z ${domainList} ]]; then
        echoContent red " ---> 域名不可为空"
        setVMessWSRoutingOutbounds
    fi

    if [[ -n "${setVMessWSTLSAddress}" ]]; then
        removeXrayOutbound VMess-out

        echo
        read -r -p "请输入VMess+WS+TLS的端口:" setVMessWSTLSPort
        echo
        if [[ -z "${setVMessWSTLSPort}" ]]; then
            echoContent red " ---> 端口不可为空"
        fi

        read -r -p "请输入VMess+WS+TLS的UUID:" setVMessWSTLSUUID
        echo
        if [[ -z "${setVMessWSTLSUUID}" ]]; then
            echoContent red " ---> UUID不可为空"
        fi

        read -r -p "请输入VMess+WS+TLS的Path路径:" setVMessWSTLSPath
        echo
        if [[ -z "${setVMessWSTLSPath}" ]]; then
            echoContent red " ---> 路径不可为空"
        elif ! echo "${setVMessWSTLSPath}" | grep -q "/"; then
            setVMessWSTLSPath="/${setVMessWSTLSPath}"
        fi
        addXrayOutbound "VMess-out"
        addXrayRouting VMess-out outboundTag "${domainList}"
        reloadCore
        echoContent green " ---> 添加分流成功"
        return 0
    fi
    echoContent red " ---> 地址不可为空"
    setVMessWSRoutingOutbounds
}

# 移除VMess+WS+TLS分流
removeVMessWSRouting() {

    removeXrayOutbound VMess-out
    unInstallRouting VMess-out outboundTag

    reloadCore
    echoContent green " ---> 卸载成功"
}

# 重启核心
reloadCore() {
    # An explicit list keeps staged SOCKS5 changes and rollback on the same cores.
    if [[ "${1:-}" == transaction && $# -gt 1 ]]; then
        shift
        local core
        for core in "$@"; do
            case "$core" in
            xray)
                handleXray stop transaction || return 1
                handleXray start transaction staged || return 1
                ;;
            sing-box)
                handleSingBox stop transaction || return 1
                handleSingBox start transaction staged || return 1
                ;;
            *) return 1 ;;
            esac
        done
        return 0
    fi
    readInstallType

    if [[ "${coreInstallType}" == "1" ]]; then
        local routingMode=keep
        if [[ "${1:-}" == rules || "${1:-}" == xray-rules ]]; then routingMode=rules; fi
        xrayRoutingApply "$routingMode" true || return 1
    fi
    if echo "${currentInstallProtocolType}" | grep -q ",20," || [[ "${coreInstallType}" == "2" || -n "${singBoxConfigPath}" ]]; then
        handleSingBox stop "${1:-}" || return 1
        handleSingBox start "${1:-}" || return 1
    fi
}

# dns分流
dnsRouting() {

    if [[ -z "${configPath}" ]]; then
        echoContent red " ---> 未安装，请使用脚本安装"
        read -r -p "按回车键返回主菜单..." _
        menu
        return 0
    fi
    echoContent skyBlue "\n功能 1/${totalProgress} : DNS分流"
    echoContent red "\n=============================================================="
    echoContent yellow "# 注意事项"
    echoContent yellow "# 使用教程：https://www.v2ray-agent.com/archives/1683226921000 \n"

    echoContent yellow "1.添加"
    echoContent yellow "2.卸载"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "0.返回智能分流菜单"
    echoContent red "=============================================================="
    read -r -p "请选择 [0-2]: " selectType

    case ${selectType} in
    0 | "")
        routingToolsMenu 1
        ;;
    1)
        setUnlockDNS
        read -r -p "按回车键返回智能分流菜单..." _
        routingToolsMenu 1
        ;;
    2)
        removeUnlockDNS
        read -r -p "按回车键返回智能分流菜单..." _
        routingToolsMenu 1
        ;;
    *)
        echoContent red " ---> 选择错误，请输入 0-2"
        dnsRouting 1
        ;;
    esac
}

# SNI反向代理分流
sniRouting() {

    if [[ -z "${configPath}" ]]; then
        echoContent red " ---> 未安装，请使用脚本安装"
        read -r -p "按回车键返回主菜单..." _
        menu
        return 0
    fi
    echoContent skyBlue "\n功能 1/${totalProgress} : SNI反向代理分流"
    echoContent red "\n=============================================================="
    echoContent yellow "# 注意事项"
    echoContent yellow "# 使用教程：https://www.v2ray-agent.com/archives/1683226921000 \n"
    echoContent yellow "# sing-box不支持规则集，仅支持指定域名。\n"

    echoContent yellow "1.添加"
    echoContent yellow "2.卸载"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "0.返回智能分流菜单"
    echoContent red "=============================================================="
    read -r -p "请选择 [0-2]: " selectType

    case ${selectType} in
    0 | "")
        routingToolsMenu 1
        ;;
    1)
        setUnlockSNI
        read -r -p "按回车键返回智能分流菜单..." _
        routingToolsMenu 1
        ;;
    2)
        removeUnlockSNI
        read -r -p "按回车键返回智能分流菜单..." _
        routingToolsMenu 1
        ;;
    *)
        echoContent red " ---> 选择错误，请输入 0-2"
        sniRouting 1
        ;;
    esac
}
# 设置SNI分流
setUnlockSNI() {
    read -r -p "请输入分流的SNI IP:" setSNIP
    if [[ -n ${setSNIP} ]]; then
        echoContent red "=============================================================="

        if [[ "${coreInstallType}" == 1 ]]; then
            echoContent yellow "录入示例:netflix,disney,hulu"
            read -r -p "请按照上面示例录入域名:" xrayDomainList
            local hosts={}
            while read -r domain; do
                local matchedRuleValue
                matchedRuleValue=$(getDLCMatchedRuleValue "${domain}" "/etc/v2ray-agent/xray")
                hosts=$(echo "${hosts}" | jq -r --arg key "${matchedRuleValue}" --arg value "${setSNIP}" '. + {($key):$value}')
            done < <(echo "${xrayDomainList}" | tr ',' '\n')
            cat <<EOF >${configPath}11_dns.json
{
    "dns": {
        "hosts":${hosts},
        "servers": [
            "8.8.8.8",
            "1.1.1.1"
        ]
    }
}
EOF
        fi
        if [[ -n "${singBoxConfigPath}" ]]; then
            echoContent yellow "录入示例:www.netflix.com,www.google.com"
            read -r -p "请按照上面示例录入域名:" singboxDomainList
            addSingBoxDNSConfig "${setSNIP}" "${singboxDomainList}" "predefined"
        fi
        echoContent yellow " ---> SNI反向代理分流成功"
        reloadCore
    else
        echoContent red " ---> SNI IP不可为空"
    fi
    return 0
}

# 添加xray dns 配置
addXrayDNSConfig() {
    local ip=$1
    local domainList=$2
    local domains=[]
    while read -r line; do
        local matchedRuleValue
        matchedRuleValue=$(getDLCMatchedRuleValue "${line}" "/etc/v2ray-agent/xray")
        domains=$(echo "${domains}" | jq -r --arg rule "${matchedRuleValue}" '. += [$rule]')
    done < <(echo "${domainList}" | tr ',' '\n')

    if [[ "${coreInstallType}" == "1" ]]; then

        cat <<EOF >${configPath}11_dns.json
{
    "dns": {
        "servers": [
            {
                "address": "${ip}",
                "port": 53,
                "domains": ${domains},
                "skipFallback": true
            },
        "localhost"
        ]
    }
}
EOF
    fi
}

# 添加sing-box dns配置
addSingBoxDNSConfig() {
    local ip=$1
    local domainList=$2
    local actionType=$3

    local rules=
    rules=$(initSingBoxRules "${domainList}" "dns")
    # domain精确匹配规则
    local domainRules=
    domainRules=$(echo "${rules}" | jq .domainRules)

    # ruleSet规则集
    local ruleSet=
    ruleSet=$(echo "${rules}" | jq .ruleSet)

    # ruleSet规则tag
    local ruleSetTag=[]
    if [[ "$(echo "${ruleSet}" | jq '.|length')" != "0" ]]; then
        ruleSetTag=$(echo "${ruleSet}" | jq '.|map(.tag)')
    fi
    if [[ -n "${singBoxConfigPath}" ]]; then
        if [[ "${actionType}" == "predefined" ]]; then
            local predefined={}
            while read -r line; do
                predefined=$(echo "${predefined}" | jq ".\"${line}\"=\"${ip}\"")
            done < <(echo "${domainList}" | tr ',' '\n' | grep -v '^$' | sort -n | uniq | paste -sd ',' | tr ',' '\n')

            cat <<EOF >"${singBoxConfigPath}dns.json"
{
  "dns": {
    "servers": [
        {
            "tag": "local",
            "type": "local"
        },
        {
            "tag": "hosts",
            "type": "hosts",
            "predefined": ${predefined}
        }
    ],
    "rules": [
        {
            "action": "route",
            "domain_regex":${domainRules},
            "server":"hosts"
        }
    ]
  }
}
EOF
        else
            cat <<EOF >"${singBoxConfigPath}dns.json"
{
  "dns": {
    "servers": [
      {
        "tag": "local",
        "type": "local"
      },
      {
        "tag": "dnsRouting",
        "type": "udp",
        "server": "${ip}"
      }
    ],
    "rules": [
      {
        "action": "route",
        "rule_set": ${ruleSetTag},
        "domain_regex": ${domainRules},
        "server":"dnsRouting"
      }
    ]
  },
  "route":{
    "rule_set":${ruleSet}
  }
}
EOF
        fi
    fi
}
# 设置dns
setUnlockDNS() {
    read -r -p "请输入分流的DNS:" setDNS
    if [[ -n ${setDNS} ]]; then
        echoContent red "=============================================================="
        echoContent yellow "录入示例:netflix,disney,hulu"
        read -r -p "请按照上面示例录入域名:" domainList

        if [[ "${coreInstallType}" == "1" ]]; then
            addXrayDNSConfig "${setDNS}" "${domainList}"
        fi

        if [[ -n "${singBoxConfigPath}" ]]; then
            addSingBoxOutbound 01_direct_outbound
            addSingBoxDNSConfig "${setDNS}" "${domainList}"
        fi

        reloadCore

        echoContent yellow "\n ---> 如还无法观看可以尝试以下两种方案"
        echoContent yellow " 1.重启vps"
        echoContent yellow " 2.卸载dns解锁后，修改本地的[/etc/resolv.conf]DNS设置并重启vps\n"
    else
        echoContent red " ---> dns不可为空"
    fi
    return 0
}

# 移除 DNS分流
removeUnlockDNS() {
    if [[ "${coreInstallType}" == "1" && -f "${configPath}11_dns.json" ]]; then
        cat <<EOF >${configPath}11_dns.json
{
	"dns": {
		"servers": [
			"localhost"
		]
	}
}
EOF
    fi

    if [[ -n "${singBoxConfigPath}" && -f "${singBoxConfigPath}dns.json" ]]; then
        cat <<EOF >${singBoxConfigPath}dns.json
{
    "dns": {
        "servers":[
            {
                "tag":"local",
                "type":"local"
            }
        ]
    }
}
EOF
    fi

    reloadCore

    echoContent green " ---> 卸载成功"

    return 0
}

# 移除SNI分流
removeUnlockSNI() {
    if [[ "${coreInstallType}" == 1 ]]; then
        cat <<EOF >${configPath}11_dns.json
{
    "dns": {
        "servers": [
            "localhost"
        ]
    }
}
EOF
    fi

    if [[ -n "${singBoxConfigPath}" && -f "${singBoxConfigPath}dns.json" ]]; then
        cat <<EOF >${singBoxConfigPath}dns.json
{
    "dns": {
        "servers":[
            {
                "tag":"local",
                "type":"local"
            }
        ]
    }
}
EOF
    fi

    reloadCore
    echoContent green " ---> 卸载成功"

    return 0
}

# sing-box 个性化安装
customSingBoxInstall() {
    echoContent skyBlue "\n========================个性化安装============================"
    echoContent yellow "0.VLESS+Vision+TCP"
    echoContent yellow "1.VLESS+TLS+WS[仅CDN推荐]"
    echoContent yellow "3.VMess+TLS+WS[仅CDN推荐]"
    echoContent yellow "4.Trojan+TLS[不推荐]"
    echoContent yellow "6.Hysteria2"
    echoContent yellow "7.VLESS+Reality+Vision"
    echoContent yellow "8.VLESS+Reality+gRPC"
    echoContent yellow "9.Tuic"
    echoContent yellow "10.Naive"
    echoContent yellow "11.VMess+TLS+HTTPUpgrade"
    echoContent yellow "13.anytls"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "直接回车 返回选择核心 (0 为 VLESS+Vision+TCP 协议)"
    echoContent red "=============================================================="

    read -r -p "请选择[多选]，[例如:1,2,3]:" selectCustomInstallType
    echoContent skyBlue "--------------------------------------------------------------"
    if [[ -z "${selectCustomInstallType}" ]]; then
        selectCoreInstall
        return 0
    fi
    if echo "${selectCustomInstallType}" | grep -q "，"; then
        echoContent red " ---> 请使用英文逗号分隔"
        customSingBoxInstall
        return 0
    fi
    if [[ "${selectCustomInstallType}" != "10" ]] && [[ "${selectCustomInstallType}" != "11" ]] && [[ "${selectCustomInstallType}" != "13" ]] && ((${#selectCustomInstallType} >= 2)) && ! echo "${selectCustomInstallType}" | grep -q ","; then
        echoContent red " ---> 多选请使用英文逗号分隔"
        customSingBoxInstall
        return 0
    fi
    if [[ "${selectCustomInstallType: -1}" != "," ]]; then
        selectCustomInstallType="${selectCustomInstallType},"
    fi
    if [[ "${selectCustomInstallType:0:1}" != "," ]]; then
        selectCustomInstallType=",${selectCustomInstallType},"
    fi

    if [[ "${selectCustomInstallType//,/}" =~ ^[0-9]+$ ]]; then
        runCustomSingBoxInstall
    else
        echoContent red " ---> 输入不合法"
        customSingBoxInstall
    fi
}

# 执行 sing-box 个性化/预设安装流程
runCustomSingBoxInstall() {
    selectCoreType=2
    readLastInstallationConfig
    confirmCrossCoreDeletion sing-box || return 1
    totalProgress=9
    installTools 1 || return 1
    # 申请tls
    if echo "${selectCustomInstallType}" | grep -q -E ",0,|,1,|,3,|,4,|,6,|,9,|,10,|,11,|,13,"; then
        initTLSNginxConfig 2 || return 1
        installTLS 3 || return 1
        handleNginx stop || return 1
    fi

    installSingBox 4 || return 1
    installSingBoxService 5 || return 1
    unInstallSubscribe || return 1
    handleNginx stop || return 1
    reinstallCoreConfig sing-box custom 6 start || return 1
    installCronTLS 7
    # 生成账号
    checkGFWStatue 8
    showAccounts 9
}

# 一键无域名Xray-core Reality
installXrayReality() {
    selectCustomInstallType=",7,"
    readLastInstallationConfig
    confirmCrossCoreDeletion xray || return 1
    totalProgress=6
    installTools 1 || return 1

    handleNginx stop || return 1

    # 安装Xray
    installXray 2 false || return 1
    installXrayService 3 || return 1
    unInstallSubscribe || return 1
    reinstallCoreConfig xray custom 4 skip || return 1
    # 生成账号
    checkGFWStatue 5
    showAccounts 6
}
# 一键无域名sing-box Reality
installSingBoxReality() {

    selectCustomInstallType=",7,"
    readLastInstallationConfig
    confirmCrossCoreDeletion sing-box || return 1
    totalProgress=6
    installTools 1 || return 1

    installSingBox 2 || return 1
    installSingBoxService 3 || return 1
    unInstallSubscribe || return 1
    handleNginx stop || return 1
    reinstallCoreConfig sing-box custom 4 skip || return 1
    # 生成账号
    checkGFWStatue 5
    showAccounts 6
}
# Xray-core个性化安装
customXrayInstall() {
    echoContent skyBlue "\n========================个性化安装============================"
    echoContent yellow "VLESS前置，默认安装0，无域名安装Reality只选择7即可"
    echoContent yellow "0.VLESS+TLS_Vision+TCP[推荐]"
    echoContent yellow "1.VLESS+TLS+WS[仅CDN推荐]"
    #    echoContent yellow "2.Trojan+TLS+gRPC[仅CDN推荐]"
    echoContent yellow "3.VMess+TLS+WS[仅CDN推荐]"
    echoContent yellow "4.Trojan+TLS[不推荐]"
    echoContent yellow "6.Hysteria2"
    #    echoContent yellow "5.VLESS+TLS+gRPC[仅CDN推荐]"
    echoContent yellow "7.VLESS+Reality+uTLS+Vision[推荐]"
    # echoContent yellow "8.VLESS+Reality+gRPC"
    echoContent yellow "12.VLESS+REALITY+XHTTP"
    echoContent yellow "14.VLESS+XHTTP+TLS[支持CDN，随机端口，无需Nginx]"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "直接回车 返回选择核心 (0 为 VLESS+TLS_Vision+TCP 协议)"
    echoContent red "=============================================================="
    read -r -p "请选择[多选]，[例如:1,2,3]:" selectCustomInstallType
    echoContent skyBlue "--------------------------------------------------------------"
    if [[ -z "${selectCustomInstallType}" ]]; then
        selectCoreInstall
        return 0
    fi
    if echo "${selectCustomInstallType}" | grep -q "，"; then
        echoContent red " ---> 请使用英文逗号分隔"
        customXrayInstall
        return 0
    fi
    if [[ "${selectCustomInstallType}" != "12" && "${selectCustomInstallType}" != "14" ]] && ((${#selectCustomInstallType} >= 2)) && ! echo "${selectCustomInstallType}" | grep -q ","; then
        echoContent red " ---> 多选请使用英文逗号分隔"
        customXrayInstall
        return 0
    fi
    selectCustomInstallType=$(normalizeXrayInstallSelection "${selectCustomInstallType}")
    if [[ "${selectCustomInstallType//,/}" =~ ^[0-9]+$ ]]; then
        runCustomXrayInstall
    else
        echoContent red " ---> 输入不合法"
        customXrayInstall
    fi
}

# 跨核心覆盖或重装前确认并自动备份 /etc/v2ray-agent
confirmCrossCoreDeletion() {
    local targetCore=${1:-} handoffMode=${2:-}
    if [[ "${crossCoreConfirmed}" == "true" ]]; then
        crossCoreConfirmed=false
        return 0
    fi
    readInstallType
    local conflictMsg=""
    if [[ "${targetCore}" == "xray" ]]; then
        if [[ -f /etc/v2ray-agent/sing-box/conf/config.json ]] || [[ -d /etc/v2ray-agent/sing-box/conf/config && -n "$(ls -A /etc/v2ray-agent/sing-box/conf/config 2>/dev/null)" ]]; then
            conflictMsg="检测到已安装 sing-box 核心/配置，继续安装 Xray-core 将停止并清理 sing-box 既有配置（TLS 证书除外）"
        fi
        if [[ -z "${conflictMsg}" && -d /etc/v2ray-agent/xray/conf && -n "$(ls -A /etc/v2ray-agent/xray/conf 2>/dev/null)" ]]; then
            conflictMsg="检测到已存在 Xray-core 配置，继续将覆盖重装（历史记录可按提示复用）"
        fi
    elif [[ "${targetCore}" == "sing-box" ]]; then
        if [[ -d /etc/v2ray-agent/xray/conf && -n "$(ls -A /etc/v2ray-agent/xray/conf 2>/dev/null)" ]]; then
            conflictMsg="检测到已安装 Xray-core 核心/配置，继续安装 sing-box 将停止并清理 Xray-core 既有配置（TLS 证书除外）"
        elif [[ -f /etc/v2ray-agent/sing-box/conf/config.json ]] || [[ -d /etc/v2ray-agent/sing-box/conf/config && -n "$(ls -A /etc/v2ray-agent/sing-box/conf/config 2>/dev/null)" ]]; then
            conflictMsg="检测到已存在 sing-box 配置，继续将覆盖重装（历史记录可按提示复用）"
        fi
    fi
    if [[ -z "${conflictMsg}" ]]; then
        return 0
    fi
    echoContent red "\n  ! 注意：${conflictMsg}！"
    echoContent yellow "    • 确认继续后将自动备份 /etc/v2ray-agent 至 /etc/v2ray-agent.backup.<时间戳>.tar.gz"
    local confirmInstall=""
    read -r -p "  确认继续覆盖/重装？[y/N]: " confirmInstall
    if [[ "${confirmInstall}" != "y" && "${confirmInstall}" != "Y" ]]; then
        echoContent green " ---> 已取消安装"
        return 1
    fi
    if [[ -d /etc/v2ray-agent ]]; then
        local backupArchive="/etc/v2ray-agent.backup.$(date +%Y%m%d%H%M%S).tar.gz"
        if tar -czf "${backupArchive}" -C /etc v2ray-agent >/dev/null 2>&1; then
            echoContent green " ---> 已自动备份原配置至 ${backupArchive}"
        else
            echoContent red " ---> 自动备份失败，已中止安装"
            return 1
        fi
    fi
    if [[ "${handoffMode}" == "handoff" ]]; then
        crossCoreConfirmed=true
    else
        crossCoreConfirmed=false
    fi
    return 0
}

# 执行 Xray-core 个性化/预设安装流程
runCustomXrayInstall() {
    selectCoreType=1
    selectCustomInstallType=$(normalizeXrayInstallSelection "${selectCustomInstallType}")
    readLastInstallationConfig
    confirmCrossCoreDeletion xray || return 1
    # checkBTPanel
    # check1Panel
    totalProgress=12
    installTools 1 || return 1
    if [[ -n "${btDomain}" ]]; then
        echoContent skyBlue "\n进度  3/${totalProgress} : 检测到宝塔面板/1Panel，跳过申请TLS步骤"
        handleXray stop
        if xraySelectionNeedsCustomPort "${selectCustomInstallType}"; then
            customPortFunction || return 1
        fi
    else
        # 申请tls
        if xraySelectionNeedsCertificate "${selectCustomInstallType}"; then
            initTLSNginxConfig 2 || return 1
            handleXray stop
            installTLS 3 || return 1
        else
            echoContent skyBlue "\n进度  2/${totalProgress} : 检测到仅安装Reality，跳过TLS证书步骤"
        fi
    fi

    handleNginx stop || return 1
    # 随机path
    if echo "${selectCustomInstallType}" | grep -qE ",1,|,2,|,3,|,5,|,12,|,14,"; then
        randomPathFunction 4
    fi
    if [[ -n "${btDomain}" ]]; then
        echoContent skyBlue "\n进度  6/${totalProgress} : 检测到宝塔面板/1Panel，跳过伪装网站"
    elif ! xraySelectionNeedsNginx "${selectCustomInstallType}"; then
        echoContent skyBlue "\n进度  6/${totalProgress} : 所选协议无需Nginx，跳过伪装网站"
    else
        nginxBlog 6
    fi
    unInstallSubscribe || return 1
    local nginxMode=skip
    if xraySelectionNeedsNginx "${selectCustomInstallType}"; then
        updateRedirectNginxConf
        nginxMode=start
    fi

    # 安装Xray
    installXray 7 false || return 1
    installXrayService 8 || return 1
    reinstallCoreConfig xray custom 9 "$nginxMode" || return 1
    if xraySelectionNeedsCertificate "${selectCustomInstallType}"; then
        installCronTLS 10
    fi
    # 生成账号
    checkGFWStatue 11
    showAccounts 12
}

# 黄金抗封锁 3 件套一键部署 (,0,6,7,)
installGoldenTrio() {
    echoContent skyBlue "\n===================== 黄金抗封锁 3 件套预设 ====================="
    echoContent green  "  协议组合 : VLESS+Reality[Vision] + Hysteria2 + VLESS+TCP[TLS_Vision]"
    echoContent yellow "  零冲突端口自动分配:"
    echoContent white  "    • VLESS+Reality(Vision)  -> TCP 443  (主力抗封锁 / 免TLS防探测)"
    echoContent white  "    • Hysteria2 (QUIC)       -> UDP 443  (弱网/高丢包高速通道)"
    echoContent white  "    • VLESS+TCP(TLS_Vision)  -> TCP 8443 (伪装站点回落兜底)"
    echoContent yellow "  提示：部署前请准备 1 个已解析到本机的域名（用于 Hy2 与 Vision TLS）"
    echoContent red "================================================================"
    echoContent yellow "  1. Xray-core 单核部署 (推荐，单进程原生直跑三大协议)"
    echoContent yellow "  2. sing-box 核心部署"
    echoContent skyBlue "  0. 返回部署菜单"
    echoContent red "================================================================"
    local trioCoreChoice rc=0
    read -r -p "请选择部署核心 [0-2]: " trioCoreChoice

    case "${trioCoreChoice}" in
    1 | 2)
        local targetTrioCore
        targetTrioCore=$([[ "${trioCoreChoice}" == "1" ]] && echo xray || echo sing-box)
        goldenTrioPreset=true
        selectCustomInstallType=",0,6,7,"
        confirmCrossCoreDeletion "${targetTrioCore}" handoff || {
            goldenTrioPreset=false
            crossCoreConfirmed=false
            read -r -p "按回车键返回部署菜单..." _
            deployNodeMenu
            return 0
        }
        if [[ "${trioCoreChoice}" == "1" ]]; then
            runCustomXrayInstall
        else
            runCustomSingBoxInstall
        fi
        rc=$?
        goldenTrioPreset=false
        crossCoreConfirmed=false
        return ${rc}
        ;;
    0 | "")
        deployNodeMenu
        ;;
    *)
        echoContent red " ---> 输入无效，请重新选择"
        installGoldenTrio
        ;;
    esac
}

# 选择核心安装sing-box、xray-core
selectCoreInstall() {
    echoContent skyBlue "\n========================= 选择安装核心 ========================="
    echoContent yellow "  1. Xray-core  (推荐 Reality / XHTTP / Vision 高性能组合)"
    echoContent yellow "  2. sing-box   (推荐 Hysteria2 / TUIC / 多协议全能核心)"
    echoContent skyBlue "  0. 返回部署菜单"
    echoContent red "================================================================"
    read -r -p "请选择 [0-2]: " selectCoreType
    case ${selectCoreType} in
    0 | "")
        deployNodeMenu
        ;;
    1)
        if [[ "${selectInstallType}" == "1" ]]; then
            xrayCoreInstall
        elif [[ "${selectInstallType}" == "2" ]]; then
            customXrayInstall
        elif [[ "${selectInstallType}" == "3" ]]; then
            installXrayReality
        fi
        ;;
    2)
        if [[ "${selectInstallType}" == "1" ]]; then
            singBoxInstall
        elif [[ "${selectInstallType}" == "2" ]]; then
            customSingBoxInstall
        elif [[ "${selectInstallType}" == "3" ]]; then
            installSingBoxReality
        fi
        ;;
    *)
        echoContent red ' ---> 选择错误，请重新选择'
        selectCoreInstall
        ;;
    esac
}

# xray-core 安装
xrayCoreInstall() {
    readLastInstallationConfig
    confirmCrossCoreDeletion xray || return 1
    # checkBTPanel
    # check1Panel
    selectCustomInstallType=
    totalProgress=12
    installTools 2 || return 1
    if [[ -n "${btDomain}" ]]; then
        echoContent skyBlue "\n进度  3/${totalProgress} : 检测到宝塔面板/1Panel，跳过申请TLS步骤"
        handleXray stop
        customPortFunction || return 1
    else
        # 申请tls
        initTLSNginxConfig 3 || return 1
        handleXray stop
        installTLS 4 || return 1
    fi

    handleNginx stop || return 1
    randomPathFunction 5

    # 安装Xray
    installXray 6 false || return 1
    installXrayService 7 || return 1
    unInstallSubscribe || return 1
    if [[ -n "${btDomain}" ]]; then
        echoContent skyBlue "\n进度  11/${totalProgress} : 检测到宝塔面板/1Panel，跳过伪装网站"
    else
        nginxBlog 10
    fi
    updateRedirectNginxConf

    reinstallCoreConfig xray all 8 start || return 1
    installCronTLS 9
    # 生成账号
    checkGFWStatue 11
    showAccounts 12
}

# sing-box 全部安装
singBoxInstall() {
    readLastInstallationConfig
    confirmCrossCoreDeletion sing-box || return 1
    # checkBTPanel
    # check1Panel
    selectCustomInstallType=
    totalProgress=8
    installTools 2 || return 1
    if [[ -n "${btDomain}" ]]; then
        echoContent skyBlue "\n进度  3/${totalProgress} : 检测到宝塔面板/1Panel，跳过申请TLS步骤"
        handleXray stop
        customPortFunction || return 1
    else
        # 申请tls
        initTLSNginxConfig 3 || return 1
        handleXray stop
        installTLS 4 || return 1
    fi

    handleNginx stop || return 1

    installSingBox 5 || return 1
    installSingBoxService 6 || return 1
    unInstallSubscribe || return 1
    reinstallCoreConfig sing-box all 7 start || return 1
    installCronTLS 8
    # 生成账号
    showAccounts 9
}

# 核心管理
coreVersionManageMenu() {
    if [[ -z "${coreInstallType}" && -z "${singBoxConfigPath}" ]]; then
        echoContent red "\n ---> 未检测到任何已安装的核心，请先执行安装！"
        read -r -p "按回车键返回主菜单..." _
        menu
        return 0
    fi
    echoContent skyBlue "\n========================= 核心服务管理 ========================="
    echoContent yellow "  1. Xray-core 管理 (升级正式版/预览版/回退/启停/Geo规则/日志)"
    echoContent yellow "  2. sing-box 管理  (升级正式版/预览版/启停/日志)"
    echoContent skyBlue "  0. 返回主菜单"
    echoContent red "================================================================"
    read -r -p "请选择 [0-2]: " selectCore

    if [[ "${selectCore}" == "1" ]]; then
        xrayVersionManageMenu 1
    elif [[ "${selectCore}" == "2" ]]; then
        singBoxVersionManageMenu 1
    elif [[ "${selectCore}" == "0" || -z "${selectCore}" ]]; then
        menu
    else
        echoContent red " ---> 输入编号无效，请重新输入 [0-2]"
        coreVersionManageMenu 1
    fi
}
# 定时任务检查
cronFunction() {
    if [[ "${cronName}" == "RenewTLS" ]]; then
        renewalTLS
        exit 0
    elif [[ "${cronName}" == "UpdateGeo" ]]; then
        if ! updateGeoSite >>/etc/v2ray-agent/crontab_updateGeoSite.log 2>&1; then
            echoContent red " ---> geo更新失败:$(date "+%F %H:%M:%S")" >>/etc/v2ray-agent/crontab_updateGeoSite.log
            exit 1
        fi
        echoContent green " ---> geo更新日期:$(date "+%F %H:%M:%S")" >>/etc/v2ray-agent/crontab_updateGeoSite.log
        exit 0
    fi
}
# 账号管理
manageAccount() {
    if [[ "${currentInstallProtocolType}" == ",20," ]]; then
        echoContent yellow " ---> 仅安装 SOCKS5 入站，请通过 Socks5 入站菜单管理配置"
        read -r -p "按回车键返回主菜单..." _
        menu
        return 0
    fi
    if [[ -z "${configPath}" ]]; then
        echoContent red "\n ---> 未检测到已安装的协议配置，请先安装！"
        read -r -p "按回车键返回主菜单..." _
        menu
        return 0
    fi

    echoContent skyBlue "\n======================== 账号与订阅管理 ========================"
    echoContent yellow "提示：添加/删除用户会自动同步到所有已安装的协议与订阅中"
    echoContent red "================================================================"
    echoContent yellow "  1. 查看节点账号 (连接链接 / 订阅详情)"
    echoContent yellow "  2. 查看用户订阅 (通用 Base64 / Clash.Meta / sing-box)"
    echoContent yellow "  3. 生成/更新订阅 (重新生成全部用户订阅)"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent yellow "  4. 添加新用户   (支持自定义 email 与 UUID)"
    echoContent yellow "  5. 删除已有用户"
    echoContent yellow "  6. 远程订阅合并 (添加/管理其他外部订阅)"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent skyBlue "  0. 返回主菜单"
    echoContent red "================================================================"
    read -r -p "请选择 [0-6]: " manageAccountStatus
    case "${manageAccountStatus}" in
    0 | "")
        menu
        ;;
    1)
        local rc=0
        viewAccountsByUser || rc=$?
        if [[ ${rc} -eq 2 ]]; then
            manageAccount 1
            return 0
        fi
        read -r -p "按回车键返回账号与订阅管理..." _
        manageAccount 1
        ;;
    2)
        local rc=0
        viewSubscriptionByUser || rc=$?
        if [[ ${rc} -eq 2 ]]; then
            manageAccount 1
            return 0
        fi
        read -r -p "按回车键返回账号与订阅管理..." _
        manageAccount 1
        ;;
    3)
        subscribe
        read -r -p "按回车键返回账号与订阅管理..." _
        manageAccount 1
        ;;
    4)
        addUser
        read -r -p "按回车键返回账号与订阅管理..." _
        manageAccount 1
        ;;
    5)
        removeUser
        read -r -p "按回车键返回账号与订阅管理..." _
        manageAccount 1
        ;;
    6)
        addSubscribeMenu 1
        ;;
    *)
        echoContent red " ---> 输入编号无效，请重新输入 [0-6]"
        manageAccount 1
        ;;
    esac
}

viewAccountsByUser() {
    readInstallType
    local users tempDir rc=0
    users=$(collectAccountUsers) || return 1
    selectAccountUser "${users}" || {
        rc=$?
        if [[ ${rc} -eq 2 ]]; then return 2; fi
        return ${rc}
    }
    tempDir=$(mktemp -d) || return 1
    chmod 700 "${tempDir}" || {
        rm -rf "${tempDir}"
        return 1
    }
    (
        trap 'rm -rf "${tempDir}"' EXIT
        showAccounts 1 "${accountSelectionKey}" "${tempDir}"
    )
}

# Shared subscription presentation for viewing and generation.
showUserSubscriptions() {
    local subscriptionUser=$1 emailMd5=$2 currentDomain=$3
    local publishDir=$4 subscriptionScheme=$5
    local format file subscriptionURL title description index=0
    local -a availableFormats=()
    for format in default clashMetaProfiles sing-box; do
        file="${publishDir}/${format}/${emailMd5}"
        [[ -s "${file}" ]] && availableFormats+=("${format}")
    done
    echoContent skyBlue "\n=============================================================="
    echoContent green   "                 【 用户订阅专属链接 】"
    echoContent skyBlue "=============================================================="
    printf '  账号标识: \033[93m%s\033[0m   |   可用订阅: \033[93m%s\033[0m 种\n' "${subscriptionUser}" "${#availableFormats[@]}"
    if [[ ${#availableFormats[@]} -eq 0 ]]; then
        echoContent yellow "  该用户尚无已生成的订阅文件，请先使用 [3. 生成/更新订阅]。"
        echoContent skyBlue "==============================================================\n"
        return 1
    fi
    for format in "${availableFormats[@]}"; do
        index=$((index + 1))
        case "${format}" in
        default)
            title="通用格式订阅 (Base64)"
            description="适用于 v2rayN / v2rayNG / Shadowrocket 等"
            ;;
        clashMetaProfiles)
            title="Clash Meta (Mihomo) 订阅"
            description="适用于 Clash Verge Rev / FlClash / Mihomo Party (含精细分流)"
            ;;
        sing-box)
            title="sing-box 客户端专属订阅"
            description="适用于 sing-box 官方客户端 (含全新精细分流)"
            ;;
        esac
        echoContent white "──────────────────────────────────────────────────────────────"
        printf '  \033[92m[%02d]\033[0m ' "${index}"
        echoContent skyBlue "${title}"
        echoContent gray "       适用: ${description}"
        subscriptionURL="${subscriptionScheme}://${currentDomain}/s/${format}/${emailMd5}"
        echoContent yellow "       链接: \c"
        echoContent brightGreen "${subscriptionURL}"
    done
    echoContent white "──────────────────────────────────────────────────────────────"
    echoContent gray "  提示：复制对应链接导入客户端即可使用，请妥善保管个人订阅。"
    echoContent skyBlue "==============================================================\n"

}

viewSubscriptionByUser() {
    readInstallType
    local users rc=0
    users=$(collectAccountUsers) || return 1
    selectAccountUser "${users}" || {
        rc=$?
        if [[ ${rc} -eq 2 ]]; then return 2; fi
        return ${rc}
    }
    readNginxSubscribe
    if [[ -z "${subscribePort}" || ! -f /etc/v2ray-agent/subscribe_local/subscribeSalt ]]; then
        echoContent yellow " ---> 尚未初始化订阅服务，正在生成/更新订阅。"
        subscribe || return 1
        readNginxSubscribe
    fi
    local subscribeSalt emailMd5 currentDomain publishDir
    subscribeSalt=$(cat /etc/v2ray-agent/subscribe_local/subscribeSalt) || return 1
    emailMd5=$(printf '%s\n' "${accountSelectionKey}${subscribeSalt}" | md5sum | awk '{print $1}')
    currentDomain=${currentHost}
    if [[ -n "${subscribePort}" ]]; then
        if [[ "${subscribeType}" == http ]]; then
            currentDomain="$(getPublicIP):${subscribePort}"
        else
            currentDomain="${currentHost}:${subscribePort}"
        fi
    elif [[ -n "${currentDefaultPort}" && "${currentDefaultPort}" != "443" ]]; then
        currentDomain="${currentHost}:${currentDefaultPort}"
    fi
    publishDir=/etc/v2ray-agent/subscribe
    showUserSubscriptions "${accountSelectionKey}" "${emailMd5}" "${currentDomain}" "${publishDir}" "${subscribeType}"
}

# 安装订阅
installSubscribe() {
    readNginxSubscribe
    local nginxSubscribeListen=
    local nginxSubscribeSSL=
    local serverName=
    local SSLType=
    local listenIPv6=
    if [[ -z "${subscribePort}" ]]; then

        nginxVersion=$(nginx -v 2>&1)

        if echo "${nginxVersion}" | grep -q "not found" || [[ -z "${nginxVersion}" ]]; then
            echoContent yellow "未检测到nginx，无法使用订阅服务\n"
            read -r -p "是否安装[y/n]？" installNginxStatus
            if [[ "${installNginxStatus}" == "y" ]]; then
                installNginxTools || return 1
            else
                echoContent red " ---> 放弃安装nginx\n"
                return 1
            fi
        fi
        echo
        echoContent yellow "开始配置订阅，请输入订阅的端口\n"

        mapfile -t result < <(initSingBoxPort "${subscribePort}")
        echo
        echoContent yellow " ---> 开始配置订阅的伪装站点\n"
        nginxBlog
        echo
        local httpSubscribeStatus=

        if ! echo "${selectCustomInstallType}" | grep -qE ",0,|,1,|,2,|,3,|,4,|,5,|,6,|,9,|,10,|,11,|,13,|,14," && ! echo "${currentInstallProtocolType}" | grep -qE ",0,|,1,|,2,|,3,|,4,|,5,|,6,|,9,|,10,|,11,|,13,|,14," && [[ -z "${domain}" ]]; then
            httpSubscribeStatus=true
        fi

        if [[ "${httpSubscribeStatus}" == "true" ]]; then

            echoContent yellow "未发现tls证书，使用无加密订阅，可能被运营商拦截，请注意风险。"
            echo
            read -r -p "是否使用http订阅[y/n]？" addNginxSubscribeStatus
            echo
            if [[ "${addNginxSubscribeStatus}" != "y" ]]; then
                echoContent yellow " ---> 退出安装"
                return 1
            fi
        else
            local subscribeServerName=
            if [[ -n "${currentHost}" ]]; then
                subscribeServerName="${currentHost}"
            else
                subscribeServerName="${domain}"
            fi

            SSLType="ssl"
            serverName="server_name ${subscribeServerName};"
            nginxSubscribeSSL="ssl_certificate /etc/v2ray-agent/tls/${subscribeServerName}.crt;ssl_certificate_key /etc/v2ray-agent/tls/${subscribeServerName}.key;"
        fi
        if [[ -n "$(curl --connect-timeout 2 -s -6 http://www.cloudflare.com/cdn-cgi/trace | grep "ip" | cut -d "=" -f 2)" ]]; then
            listenIPv6="listen [::]:${result[-1]} ${SSLType};"
        fi
        if echo "${nginxVersion}" | grep -q "1.25" && [[ $(echo "${nginxVersion}" | awk -F "[.]" '{print $3}') -gt 0 ]] || [[ $(echo "${nginxVersion}" | awk -F "[.]" '{print $2}') -gt 25 ]]; then
            nginxSubscribeListen="listen ${result[-1]} ${SSLType} so_keepalive=on;http2 on;${listenIPv6}"
        else
            nginxSubscribeListen="listen ${result[-1]} ${SSLType} so_keepalive=on;${listenIPv6}"
        fi

        cat <<EOF >${nginxConfigPath}subscribe.conf
server {
    ${nginxSubscribeListen}
    ${serverName}
    ${nginxSubscribeSSL}
    ssl_protocols              TLSv1.2 TLSv1.3;
    ssl_ciphers                TLS13_AES_128_GCM_SHA256:TLS13_AES_256_GCM_SHA384:TLS13_CHACHA20_POLY1305_SHA256:ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305;
    ssl_prefer_server_ciphers  on;

    resolver                   1.1.1.1 valid=60s;
    resolver_timeout           2s;
    client_max_body_size 100m;
    root ${nginxStaticPath};
    location ~ ^/s/(clashMeta|default|clashMetaProfiles|sing-box|sing-box_profiles)/(.*) {
        default_type 'text/plain; charset=utf-8';
        alias /etc/v2ray-agent/subscribe/\$1/\$2;
    }
    location / {
    }
}
EOF
        bootStartup nginx
        handleNginx stop
        handleNginx start
    fi
    if ! isNginxRunning; then
        handleNginx start
    fi
}
# 卸载订阅
unInstallSubscribe() {
    local subscribeConfig="${nginxConfigPath}subscribe.conf"
    local resetRealityTarget=false
    # Read the listener before deleting it; cached subscription values may be stale.
    if [[ -f "${subscribeConfig}" && -n "${realityServerName}" && -n "${realityDomainPort}" ]]; then
        if awk -v host="${realityServerName}" -v targetPort="${realityDomainPort}" '
            { sub(/#.*/, ""); config = config " " $0 }
            END {
                count = split(config, directives, ";")
                for (d = 1; d <= count; d++) {
                    n = split(directives[d], fields, /[[:space:]]+/)
                    for (i = 1; i <= n; i++) {
                        if (fields[i] == "server_name") {
                            for (j = i + 1; j <= n; j++)
                                if (fields[j] == host) matchedHost = 1
                        }
                        if (fields[i] == "listen") {
                            port = fields[i + 1]
                            sub(/^.*:/, "", port)
                            for (j = i + 2; j <= n; j++)
                                if (fields[j] == "ssl" && port == targetPort) matchedPort = 1
                        }
                    }
                }
                exit !(matchedHost && matchedPort)
            }
        ' "${subscribeConfig}"; then
            resetRealityTarget=true
        fi
    fi
    rm -f "${subscribeConfig}" || return 1
    subscribePort=
    subscribeDomain=
    subscribeType=
    if [[ "${resetRealityTarget}" == true ]]; then
        realityServerName=
        realityDomainPort=
        realityDestDomain=
    fi
    return 0
}

# 添加订阅
addSubscribeMenu() {
    echoContent skyBlue "\n===================== 添加其他机器订阅 ======================="
    echoContent yellow "1.添加"
    echoContent yellow "2.移除"
    echoContent skyBlue "--------------------------------------------------------------"
    echoContent skyBlue "0.返回账号与订阅管理"
    echoContent red "=============================================================="
    read -r -p "请选择 [0-2]: " addSubscribeStatus
    if [[ "${addSubscribeStatus}" == "0" || -z "${addSubscribeStatus}" ]]; then
        manageAccount 1
        return 0
    elif [[ "${addSubscribeStatus}" == "1" ]]; then
        addOtherSubscribe
        read -r -p "按回车键返回远程订阅菜单..." _
        addSubscribeMenu 1
    elif [[ "${addSubscribeStatus}" == "2" ]]; then
        if [[ -f "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl" ]]; then
            sed -i '/^$/d' "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl" >/dev/null 2>&1
        fi
        if [[ ! -s "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl" ]]; then
            echoContent green " ---> 未安装其他订阅"
            read -r -p "按回车键返回远程订阅菜单..." _
            addSubscribeMenu 1
            return 0
        fi
        local totalSubCount
        totalSubCount=$(wc -l < "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl" | tr -d '[:space:]')
        awk -F '[|]' '{
            if ($1 == "url") {
                printf "%d: [链接] %s (%s://%s)\n", NR, $5, $2, $3
            } else {
                print NR ":" $0
            }
        }' "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl"
        read -r -p "请选择要删除的订阅编号 [1-${totalSubCount}，仅支持单个删除，输入 0 或留空取消]: " delSubscribeIndex
        if [[ "${delSubscribeIndex}" == "0" || -z "${delSubscribeIndex}" ]]; then
            addSubscribeMenu 1
            return 0
        fi
        if ! [[ "${delSubscribeIndex}" =~ ^[1-9][0-9]*$ ]] || ((delSubscribeIndex < 1 || delSubscribeIndex > totalSubCount)); then
            echoContent red " ---> 输入编号无效，请输入 1-${totalSubCount} 之间的整数"
            addSubscribeMenu 1
            return 0
        fi

        sed -i "$((delSubscribeIndex))d" "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl" >/dev/null 2>&1

        echoContent green " ---> 其他机器订阅删除成功"
        subscribe
        read -r -p "按回车键返回远程订阅菜单..." _
        addSubscribeMenu 1
    else
        echoContent red " ---> 输入无效，请输入 0-2"
        addSubscribeMenu 1
    fi
}
# 添加其他机器订阅（支持直接粘贴订阅链接免同salt合并，兼容旧版 域名:端口:别名）
addOtherSubscribe() {
    echoContent yellow "# 注意事项:"
    echoContent green  "1. [推荐] 直接粘贴另一台机器生成的任意一条订阅链接，无需相同 salt 或 email："
    echoContent skyBlue "   示例: https://vps2.example.com:20533/s/clashMetaProfiles/xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
    echoContent yellow "2. [兼容旧版] 仍支持手动录入 域名:端口:别名（需双机 salt 与 email 一致）："
    echoContent skyBlue "   示例: www.v2ray-agent.com:443:vps1 (输入 0 或直接回车取消)\n"
    local rawInput="" remoteSubscribeUrl=""
    read -r -p "请粘贴订阅链接 或 输入 域名:端口:别名:" rawInput
    rawInput=$(echo "${rawInput}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    if [[ -z "${rawInput}" || "${rawInput}" == "0" ]]; then
        return 0
    fi
    mkdir -p /etc/v2ray-agent/subscribe_remote
    chmod 700 /etc/v2ray-agent/subscribe_remote

    if [[ "${rawInput}" =~ ^(https?)://([a-zA-Z0-9.-]+)(:([0-9]{1,5}))?/s/(clashMeta|clashMetaProfiles|default|sing-box|sing-box_profiles)/([a-fA-F0-9]{32})([/?#].*)?$ ]]; then
        local rScheme="${BASH_REMATCH[1]}" rHost="${BASH_REMATCH[2]}" rPort="${BASH_REMATCH[4]}" rMd5="${BASH_REMATCH[6]}"
        if [[ -z "${rPort}" ]]; then
            [[ "${rScheme}" == "https" ]] && rPort="443" || rPort="80"
        fi
        if ((10#${rPort} < 1 || 10#${rPort} > 65535)); then
            echoContent red " ---> 端口无效: ${rPort}（必须在 1-65535 之间）"
            return 0
        fi
        local serverAlias=""
        read -r -p "请输入节点前缀别名 (仅字母/数字/._-，直接回车默认 ${rHost}):" serverAlias
        [[ -z "${serverAlias}" ]] && serverAlias="${rHost}"
        if ! [[ "${serverAlias}" =~ ^[A-Za-z0-9._-]+$ ]]; then
            echoContent red " ---> 别名不合法，仅支持字母、数字、点、下划线和连字符"
            return 0
        fi
        local escapedAliasRegex="${serverAlias//./\\.}"
        if [[ -f "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl" ]] && grep -qE "(\|${escapedAliasRegex}\$|:${escapedAliasRegex}(:http)?\$)" /etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl; then
            echoContent red " ---> 别名 [${serverAlias}] 已被其他远程订阅占用，请更换别名避免节点重名"
            return 0
        fi
        local remoteKey="url|${rScheme}|${rHost}:${rPort}|${rMd5}|"
        if [[ -f "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl" ]] && grep -Fq "${remoteKey}" /etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl; then
            echoContent red " ---> 此订阅已添加"
            return 0
        fi
        remoteSubscribeUrl="${remoteKey}${serverAlias}"
        echo "${remoteSubscribeUrl}" >>/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl
        chmod 600 /etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl
        echoContent green " ---> 已解析添加远程订阅: [${serverAlias}] ${rScheme}://${rHost}:${rPort}"
        subscribe
    elif [[ "${rawInput}" =~ ^([a-zA-Z0-9.-]+):([0-9]{1,5}):([A-Za-z0-9._-]+)$ ]]; then
        remoteSubscribeUrl="${rawInput}"
        local remotePort="${BASH_REMATCH[2]}"
        if ((10#${remotePort} < 1 || 10#${remotePort} > 65535)); then
            echoContent red " ---> 端口无效: ${remotePort}（必须在 1-65535 之间）"
            return 0
        fi
        echo
        read -r -p "是否是HTTP订阅？[y/n]" httpSubscribeStatus
        if [[ "${httpSubscribeStatus}" == "y" ]]; then
            remoteSubscribeUrl="${remoteSubscribeUrl}:http"
        fi
        if [[ -f "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl" ]] && grep -Fxq "${remoteSubscribeUrl}" /etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl; then
            echoContent red " ---> 此订阅已添加"
            return 0
        fi
        echo "${remoteSubscribeUrl}" >>/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl
        chmod 600 /etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl
        subscribe
    else
        echoContent red " ---> 格式不合法：请粘贴完整订阅链接（.../s/.../<32位ID>）或 域名:端口:别名"
        return 0
    fi
}
# clashMeta配置文件
clashMetaConfig() {
    local url=$1
    local id=$2
    local publishPath=${3:-/etc/v2ray-agent/subscribe}
    local proxiesBlock="proxies: []"
    local proxyNamesList=""
    if [[ -s "${publishPath}/clashMeta/${id}" ]]; then
        proxiesBlock=$(cat "${publishPath}/clashMeta/${id}")
        proxyNamesList=$(grep -E '^[[:space:]]*-[[:space:]]*name:' "${publishPath}/clashMeta/${id}" | sed -E 's/^[[:space:]]*-[[:space:]]*name:[[:space:]]*/      - /')
    fi
    if [[ -z "${proxyNamesList}" ]]; then
        proxyNamesList="      - DIRECT"
    fi
    cat <<EOF >"${publishPath}/clashMetaProfiles/${id}"
log-level: info
mode: rule
ipv6: false
geodata-mode: false
mixed-port: 7890
allow-lan: true
find-process-mode: strict
external-controller: 0.0.0.0:9090

profile:
  store-selected: true
  store-fake-ip: true

sniffer:
  enable: true
  force-dns-mapping: true
  parse-pure-ip: true
  override-destination: false
  sniff:
    QUIC:
      ports: [ 443 ]
    TLS:
      ports: [ 443 ]
    HTTP:
      ports: [ 80, 8080-8880 ]

dns:
  enable: true
  prefer-h3: false
  listen: 0.0.0.0:1053
  ipv6: false
  respect-rules: true
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  fake-ip-filter:
    - '*.lan'
    - '*.local'
    - '*.msftncsi.com'
    - '*.msftconnecttest.com'
    - 'msftncsi.com'
    - 'msftconnecttest.com'
    - 'localhost.ptlogin2.qq.com'
    - '+.stun.*'
    - '+.stun.*.*'
    - '+.stun.*.*.*'
  default-nameserver:
    - 223.5.5.5
    - 119.29.29.29
  proxy-server-nameserver:
    - https://223.5.5.5/dns-query
    - https://doh.pub/dns-query
  # 默认 DNS 强制走代理隧道（彻底杜绝访问随机海外测试域名时泄露国内 DNS）
  nameserver:
    - https://1.1.1.1/dns-query#DNS_Proxy
    - https://8.8.8.8/dns-query#DNS_Proxy
  # 仅明确属于中国大陆与局域网的域名才使用国内 DoH 解析
  nameserver-policy:
    '+.cn':
      - https://223.5.5.5/dns-query
      - https://doh.pub/dns-query
    "rule-set:ChinaMaxDomain,ChinaMedia,Lan":
      - https://223.5.5.5/dns-query
      - https://doh.pub/dns-query

${proxiesBlock}

proxy-groups:
  - name: 手动切换
    type: select
    proxies:
${proxyNamesList}
  - name: 自动选择
    type: url-test
    url: https://cp.cloudflare.com/generate_204
    interval: 300
    tolerance: 50
    proxies:
${proxyNamesList}

  - name: 全球代理
    type: select
    proxies:
      - 手动切换
      - 自动选择
${proxyNamesList}

  - name: 流媒体
    type: select
    proxies:
      - 手动切换
      - 自动选择
      - DIRECT
${proxyNamesList}
  - name: DNS_Proxy
    type: select
    proxies:
      - 自动选择
      - 手动切换
      - DIRECT
${proxyNamesList}

  - name: Telegram
    type: select
    proxies:
      - 手动切换
      - 自动选择
${proxyNamesList}
  - name: Google
    type: select
    proxies:
      - 手动切换
      - 自动选择
      - DIRECT
${proxyNamesList}
  - name: YouTube
    type: select
    proxies:
      - 手动切换
      - 自动选择
${proxyNamesList}
  - name: Netflix
    type: select
    proxies:
      - 流媒体
      - 手动切换
      - 自动选择
${proxyNamesList}
  - name: Spotify
    type: select
    proxies:
      - 流媒体
      - 手动切换
      - 自动选择
      - DIRECT
${proxyNamesList}
  - name: HBO
    type: select
    proxies:
      - 流媒体
      - 手动切换
      - 自动选择
${proxyNamesList}
  - name: Bing
    type: select
    proxies:
      - 手动切换
      - 自动选择
${proxyNamesList}

  - name: OpenAI
    type: select
    proxies:
      - 手动切换
      - 自动选择
${proxyNamesList}

  - name: ClaudeAI
    type: select
    proxies:
      - 手动切换
      - 自动选择
${proxyNamesList}

  - name: Disney
    type: select
    proxies:
      - 流媒体
      - 手动切换
      - 自动选择
${proxyNamesList}
  - name: GitHub
    type: select
    proxies:
      - 手动切换
      - 自动选择
      - DIRECT
${proxyNamesList}

  - name: 国内媒体
    type: select
    proxies:
      - DIRECT
      - 手动切换
  - name: 本地直连
    type: select
    proxies:
      - DIRECT
      - 自动选择
  - name: 漏网之鱼
    type: select
    proxies:
      - 全球代理
      - 手动切换
      - 自动选择
      - DIRECT

rule-providers:
  Lan:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/Lan/Lan.yaml
    path: ./ruleset/lan.yaml
  AdvertisingLite:
    type: http
    behavior: domain
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/AdvertisingLite/AdvertisingLite_Domain.yaml
    path: ./ruleset/advertising_lite.yaml
  OpenAI:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/OpenAI/OpenAI.yaml
    path: ./ruleset/openai.yaml
  ClaudeAI:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/Claude/Claude.yaml
    path: ./ruleset/claudeai.yaml
  Bing:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/Bing/Bing.yaml
    path: ./ruleset/bing.yaml
  YouTube:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/YouTube/YouTube.yaml
    path: ./ruleset/youtube.yaml
  Google:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/Google/Google.yaml
    path: ./ruleset/google.yaml
  GitHub:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/GitHub/GitHub.yaml
    path: ./ruleset/github.yaml
  Telegram:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/Telegram/Telegram.yaml
    path: ./ruleset/telegram.yaml
  Netflix:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/Netflix/Netflix.yaml
    path: ./ruleset/netflix.yaml
  Spotify:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/Spotify/Spotify.yaml
    path: ./ruleset/spotify.yaml
  HBO:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/HBO/HBO.yaml
    path: ./ruleset/hbo.yaml
  Disney:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/Disney/Disney.yaml
    path: ./ruleset/disney.yaml
  ChinaMedia:
    type: http
    behavior: classical
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/ChinaMedia/ChinaMedia.yaml
    path: ./ruleset/chinamedia.yaml
  GlobalDomain:
    type: http
    behavior: domain
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/Global/Global_Domain.yaml
    path: ./ruleset/global_domain.yaml
  ChinaMaxDomain:
    type: http
    behavior: domain
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/ChinaMax/ChinaMax_Domain.yaml
    path: ./ruleset/chinamax_domain.yaml
  ChinaMaxIPNoIPv6:
    type: http
    behavior: ipcidr
    interval: 86400
    url: https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/master/rule/Clash/ChinaMax/ChinaMax_IP_No_IPv6.yaml
    path: ./ruleset/chinamax_ip.yaml

rules:
  # 1. 局域网与私有网络直连（最高优先级，no-resolve 防止反向 DNS 解析泄露）
  - RULE-SET,Lan,本地直连,no-resolve

  # 2. 广告拦截（blackmatrix7 轻量广告域名规则）
  - RULE-SET,AdvertisingLite,REJECT

  # 3. AI 平台精准分流（blackmatrix7 专项规则）
  - RULE-SET,OpenAI,OpenAI,no-resolve
  - RULE-SET,ClaudeAI,ClaudeAI,no-resolve
  - RULE-SET,Bing,Bing,no-resolve

  # 4. 国际流媒体与常用海外服务（blackmatrix7 专项规则）
  - RULE-SET,YouTube,YouTube,no-resolve
  - RULE-SET,Google,Google,no-resolve
  - RULE-SET,GitHub,GitHub,no-resolve
  - RULE-SET,Telegram,Telegram,no-resolve
  - RULE-SET,Netflix,Netflix,no-resolve
  - RULE-SET,Spotify,Spotify,no-resolve
  - RULE-SET,HBO,HBO,no-resolve
  - RULE-SET,Disney,Disney,no-resolve

  # 5. 国内媒体与大陆全量域名优先直连（置于 GlobalDomain 之前，确保国内网站 100% 优先直连）
  - RULE-SET,ChinaMedia,国内媒体,no-resolve
  - DOMAIN-SUFFIX,cn,本地直连
  - RULE-SET,ChinaMaxDomain,本地直连

  # 6. 全球海外加速域名
  - RULE-SET,GlobalDomain,全球代理

  # 7. 大陆 IP 段与 GEOIP 兜底直连（必须加 no-resolve，防止对未知海外域名触发本地 DNS 解析导致 DNS 泄露）
  - RULE-SET,ChinaMaxIPNoIPv6,本地直连,no-resolve
  - GEOIP,CN,本地直连,no-resolve

  # 8. 最终兜底（所有未匹配的海外及随机测试域名直接发往代理远端解析，零 DNS 泄露）
  - MATCH,漏网之鱼
EOF

}
# 随机salt
initRandomSalt() {
    local chars="abcdefghijklmnopqrtuxyz"
    local initCustomPath=
    for i in {1..10}; do
        echo "${i}" >/dev/null
        initCustomPath+="${chars:RANDOM%${#chars}:1}"
    done
    echo "${initCustomPath}"
}
# 订阅
subscribe() (
    umask 022
    readInstallType
    readInstallProtocolType
    readConfigHostPathUUID
    readCustomPort
    readSingBoxConfig
    if [[ "${currentInstallProtocolType}" == ",20," ]]; then
        echoContent yellow " ---> 仅安装 SOCKS5 入站，请通过 Socks5 入站菜单管理配置"
        return 1
    fi
    installSubscribe || return 1

    readNginxSubscribe
    local publishedDir=/etc/v2ray-agent/subscribe
    local subscribePublishPath publishBackup subscribeLocalStage localBackup dirName saltPath saltBackup saltTemp status hadPublished=false hadSalt=false publishStarted=false localBackupCreated=false
    subscribePublishPath=$(mktemp -d "${publishedDir}.new.XXXXXX") || return 1
    publishBackup="${subscribePublishPath}.previous"
    subscribeLocalStage="${subscribePublishPath}.local"
    localBackup="${subscribePublishPath}.local_prev"
    saltPath=/etc/v2ray-agent/subscribe_local/subscribeSalt
    saltBackup="${subscribePublishPath}.salt.previous"
    saltTemp="${subscribePublishPath}.salt.new"
    # Roll back failed publication and remove staging files on every exit.
    trap '
    status=$?
    if [[ ${status} -ne 0 && "${localBackupCreated}" == true ]]; then
        for dirName in default clashMeta sing-box; do
            if [[ -d "${localBackup}/${dirName}" ]]; then
                rm -rf "/etc/v2ray-agent/subscribe_local/${dirName}"
                cp -a "${localBackup}/${dirName}" "/etc/v2ray-agent/subscribe_local/" || status=1
            fi
        done
    fi
    if [[ "${publishStarted}" == true && ${status} -ne 0 ]]; then
        if [[ -d "${publishBackup}" ]]; then
            rm -rf "${publishedDir}"
            mv -f "${publishBackup}" "${publishedDir}" || status=1
        elif [[ "${hadPublished}" == false ]]; then
            rm -rf "${publishedDir}"
        fi
        if [[ -f "${saltBackup}" ]]; then
            mv -f "${saltBackup}" "${saltPath}" || status=1
        elif [[ "${hadSalt}" == false ]]; then
            rm -f "${saltPath}"
        fi
    fi
    rm -rf "${subscribePublishPath}" "${publishBackup}" "${subscribeLocalStage}" "${localBackup}" "${saltBackup}" "${saltTemp}"
    exit "${status}"
    ' EXIT
    mkdir -p "${subscribePublishPath}/"{default,clashMeta,clashMetaProfiles,sing-box,sing-box_profiles} || return 1
    mkdir -p "${subscribeLocalStage}/"{default,clashMeta,sing-box} || return 1
    local renewSalt=$1
    local showStatus=$2
    if [[ "${coreInstallType}" == "1" || "${coreInstallType}" == "2" ]]; then

        echoContent skyBlue "-------------------------备注---------------------------------"
        echoContent yellow "# 查看订阅会重新生成本地账号的订阅"
        echoContent red "# 需要手动输入md5加密的salt值，如果不了解使用随机即可"
        echoContent yellow "# 不影响已添加的远程订阅的内容\n"

        if [[ -f "/etc/v2ray-agent/subscribe_local/subscribeSalt" && -n $(cat "/etc/v2ray-agent/subscribe_local/subscribeSalt") ]]; then
            if [[ -z "${renewSalt}" ]]; then
                read -r -p "读取到上次安装设置的Salt，是否使用上次生成的Salt ？[y/n]:" historySaltStatus
                if [[ "${historySaltStatus}" == "y" ]]; then
                    subscribeSalt=$(cat /etc/v2ray-agent/subscribe_local/subscribeSalt)
                else
                    read -r -p "请输入salt值, [回车]使用随机:" subscribeSalt
                fi
            else
                subscribeSalt=$(cat /etc/v2ray-agent/subscribe_local/subscribeSalt)
            fi
        else
            read -r -p "请输入salt值, [回车]使用随机:" subscribeSalt
            showStatus=
        fi

        if [[ -z "${subscribeSalt}" ]]; then
            subscribeSalt=$(initRandomSalt)
        fi
        echoContent yellow "\n ---> Salt: ${subscribeSalt}"

        showAccounts "" "" "${subscribeLocalStage}" >/dev/null || return 1
        mkdir -p "${localBackup}" /etc/v2ray-agent/subscribe_local/default /etc/v2ray-agent/subscribe_local/clashMeta /etc/v2ray-agent/subscribe_local/sing-box || return 1
        cp -a /etc/v2ray-agent/subscribe_local/default "${localBackup}/" || return 1
        cp -a /etc/v2ray-agent/subscribe_local/clashMeta "${localBackup}/" || return 1
        cp -a /etc/v2ray-agent/subscribe_local/sing-box "${localBackup}/" || return 1
        localBackupCreated=true
        rm -rf /etc/v2ray-agent/subscribe_local/default/* /etc/v2ray-agent/subscribe_local/clashMeta/* /etc/v2ray-agent/subscribe_local/sing-box/*
        cp -a "${subscribeLocalStage}/default/." /etc/v2ray-agent/subscribe_local/default/ || { echoContent red " ---> 订阅文件复制失败，正在回滚"; return 1; }
        cp -a "${subscribeLocalStage}/clashMeta/." /etc/v2ray-agent/subscribe_local/clashMeta/ || { echoContent red " ---> 订阅文件复制失败，正在回滚"; return 1; }
        cp -a "${subscribeLocalStage}/sing-box/." /etc/v2ray-agent/subscribe_local/sing-box/ || { echoContent red " ---> 订阅文件复制失败，正在回滚"; return 1; }
        if [[ -n $(ls /etc/v2ray-agent/subscribe_local/default/) ]]; then
            if [[ -f "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl" && -n $(cat "/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl") ]]; then
                if [[ -z "${renewSalt}" ]]; then
                    read -r -p "读取到其他订阅，是否更新？[y/n]" updateOtherSubscribeStatus
                else
                    updateOtherSubscribeStatus=y
                fi
            fi
            local subscribePortLocal="${subscribePort}"
            local email
            while IFS= read -r email; do
                email=$(echo "${email}" | awk -F "[d][e][f][a][u][l][t][/]" '{print $2}')

                local emailMd5=
                emailMd5=$(echo -n "${email}${subscribeSalt}"$'\n' | md5sum | awk '{print $1}')

                cat "/etc/v2ray-agent/subscribe_local/default/${email}" >>"${subscribePublishPath}/default/${emailMd5}" || return 1
                if [[ "${updateOtherSubscribeStatus}" == "y" ]]; then
                    updateRemoteSubscribe "${emailMd5}" "${email}" "${subscribePublishPath}"
                fi
                local base64Result
                base64Result=$(base64 -w 0 "${subscribePublishPath}/default/${emailMd5}") || return 1
                echo "${base64Result}" >"${subscribePublishPath}/default/${emailMd5}" || return 1
                echoContent yellow "--------------------------------------------------------------"
                local currentDomain=${currentHost}

                if [[ -n "${currentDefaultPort}" && "${currentDefaultPort}" != "443" ]]; then
                    currentDomain="${currentHost}:${currentDefaultPort}"
                fi
                if [[ -n "${subscribePortLocal}" ]]; then
                    if [[ "${subscribeType}" == "http" ]]; then
                        currentDomain="$(getPublicIP):${subscribePort}"
                    else
                        currentDomain="${currentHost}:${subscribePort}"
                    fi
                fi
                if [[ -f "/etc/v2ray-agent/subscribe_local/clashMeta/${email}" ]]; then
                    cat "/etc/v2ray-agent/subscribe_local/clashMeta/${email}" >>"${subscribePublishPath}/clashMeta/${emailMd5}" || return 1

                    sed -i '1i\proxies:' "${subscribePublishPath}/clashMeta/${emailMd5}" || return 1

                    local clashProxyUrl="${subscribeType}://${currentDomain}/s/clashMeta/${emailMd5}"
                    clashMetaConfig "${clashProxyUrl}" "${emailMd5}" "${subscribePublishPath}" || return 1
                fi
                if [[ -f "/etc/v2ray-agent/subscribe_local/sing-box/${email}" ]]; then
                    cp "/etc/v2ray-agent/subscribe_local/sing-box/${email}" "${subscribePublishPath}/sing-box_profiles/${emailMd5}" || return 1

                    echoContent skyBlue " ---> 下载 sing-box 通用配置文件"
                    if [[ "${release}" == "alpine" ]]; then
                        wget -O "${subscribePublishPath}/sing-box/${emailMd5}_download" -q --no-cache "https://raw.githubusercontent.com/BG666888/v2ray-agent/master/documents/sing-box.json?t=$(date +%s)" || return 1
                    else
                        wget -O "${subscribePublishPath}/sing-box/${emailMd5}_download" -q "${wgetShowProgressStatus}" --no-cache "https://raw.githubusercontent.com/BG666888/v2ray-agent/master/documents/sing-box.json?t=$(date +%s)" || return 1
                    fi

                    jq --slurpfile nodes "/etc/v2ray-agent/subscribe_local/sing-box/${email}" '
                      ($nodes[0] | map(.tag)) as $tags |
                      del(.inbounds[]?.stack) |
                      .outbounds |= (map(if has("outbounds") then .outbounds = (.outbounds + ($tags - .outbounds)) else . end) + ($nodes[0] | unique_by(.tag)))' \
                        "${subscribePublishPath}/sing-box/${emailMd5}_download" >"${subscribePublishPath}/sing-box/${emailMd5}_tmp" &&
                        jq -e 'type == "object" and (.outbounds | type == "array") and ((.outbounds | map(.tag) | length) == (.outbounds | map(.tag) | unique | length))' "${subscribePublishPath}/sing-box/${emailMd5}_tmp" >/dev/null 2>&1 || {
                        echoContent red " ---> 生成的 sing-box 订阅配置校验失败"
                        return 1
                    }
                    if [[ -x "/etc/v2ray-agent/sing-box/sing-box" ]]; then
                        (cd "${subscribePublishPath}/sing-box" && /etc/v2ray-agent/sing-box/sing-box check -c "${emailMd5}_tmp" >/dev/null 2>&1) || {
                            echoContent red " ---> sing-box 订阅配置 syntax 检查未通过，已中止发布"
                            return 1
                        }
                    fi
                    mv -f "${subscribePublishPath}/sing-box/${emailMd5}_tmp" "${subscribePublishPath}/sing-box/${emailMd5}" || return 1
                    rm -f "${subscribePublishPath}/sing-box/${emailMd5}_download"
                fi
                if [[ -z "${showStatus}" ]]; then
                    showUserSubscriptions "${email}" "${emailMd5}" "${currentDomain}" "${subscribePublishPath}" "${subscribeType}" || return 1
                else
                    echoContent green " ---> email:${email}，订阅已更新，请使用客户端重新拉取"
                fi

            done < <(find /etc/v2ray-agent/subscribe_local/default/ -type f)
        fi
        if [[ -f "${saltPath}" ]]; then
            cp -p "${saltPath}" "${saltBackup}" || return 1
            hadSalt=true
        fi
        printf '%s\n' "${subscribeSalt}" >"${saltTemp}" || return 1
        if [[ -d "${publishedDir}" ]]; then
            hadPublished=true
        fi
        chmod 755 "${subscribePublishPath}" || return 1
        publishStarted=true
        if [[ "${hadPublished}" == true ]]; then
            mv -f "${publishedDir}" "${publishBackup}" || return 1
        fi
        mv -f "${subscribePublishPath}" "${publishedDir}" || return 1
        mv -f "${saltTemp}" "${saltPath}" || return 1
        publishStarted=false
    else
        echoContent red " ---> 未安装伪装站点，无法使用订阅服务"
    fi
)

# 更新远程订阅
updateRemoteSubscribe() {

    local emailMD5=$1
    local email=$2
    local publishPath=${3:-/etc/v2ray-agent/subscribe}
    while read -r line; do
        local isUrlMode=false
        local subscribeType="https"
        local serverAlias="" remoteUrl="" remoteTargetMD5="${emailMD5}"

        if [[ "${line}" == url\|* ]]; then
            isUrlMode=true
            subscribeType=$(echo "${line}" | awk -F '[|]' '{print $2}')
            remoteUrl=$(echo "${line}" | awk -F '[|]' '{print $3}')
            remoteTargetMD5=$(echo "${line}" | awk -F '[|]' '{print $4}')
            serverAlias=$(echo "${line}" | awk -F '[|]' '{print $5}')
        else
            serverAlias=$(echo "${line}" | awk -F "[:]" '{print $3}')
            remoteUrl=$(echo "${line}" | awk -F "[:]" '{print $1":"$2}')
            local subscribeTypeRemote=""
            subscribeTypeRemote=$(echo "${line}" | awk -F "[:]" '{print $4}')
            if [[ -n "${subscribeTypeRemote}" ]]; then
                subscribeType="${subscribeTypeRemote}"
            fi
        fi

        local escapedEmail escapedAlias
        escapedEmail=$(escapeSedRegex "${email}")
        escapedAlias=$(escapeSedReplacement "${serverAlias}")

        local clashMetaRaw="" clashMetaProxies=""
        clashMetaRaw=$(curl -fsSL --max-time 10 "${subscribeType}://${remoteUrl}/s/clashMeta/${remoteTargetMD5}" 2>/dev/null | tr -d '\r' || true)
        if [[ -n "${clashMetaRaw}" ]] && ! echo "${clashMetaRaw}" | grep -qiE '<html|nginx' && echo "${clashMetaRaw}" | grep -qE '^[[:space:]]*-[[:space:]]*name:'; then
            if [[ "${isUrlMode}" == "true" ]]; then
                clashMetaProxies=$(echo "${clashMetaRaw}" | sed '/^[[:space:]]*proxies:[[:space:]]*$/d' | sed -E "s/^([[:space:]]*-[[:space:]]*name:[[:space:]]*)\"/\1\"[${escapedAlias}] /; t; s/^([[:space:]]*-[[:space:]]*name:[[:space:]]*)'(.*)'([[:space:]]*)$/\1\"[${escapedAlias}] \2\"\3/; t; s/^([[:space:]]*-[[:space:]]*name:[[:space:]]*)(.+)$/\1\"[${escapedAlias}] \2\"/")
            else
                clashMetaProxies=$(echo "${clashMetaRaw}" | sed '/proxies:/d' | sed "s/\"${escapedEmail}/\"${escapedEmail}_${escapedAlias}/g")
            fi
        fi

        if [[ -n "${clashMetaProxies}" ]]; then
            echo "${clashMetaProxies}" >>"${publishPath}/clashMeta/${emailMD5}"
            echoContent green " ---> clashMeta订阅 ${remoteUrl} (${serverAlias}) 更新成功"
        else
            echoContent red " ---> clashMeta订阅 ${remoteUrl} (${serverAlias}) 不存在或拉取失败"
        fi

        local default=""
        default=$(curl -fsSL --max-time 10 "${subscribeType}://${remoteUrl}/s/default/${remoteTargetMD5}" 2>/dev/null || true)

        if [[ -n "${default}" ]] && ! echo "${default}" | grep -qiE '<html|nginx'; then
            local decodedDefault=""
            decodedDefault=$(echo "${default}" | base64 -d 2>/dev/null | tr -d '\r' || true)
            if [[ "${isUrlMode}" == "true" ]]; then
                if [[ -n "${decodedDefault}" ]] && echo "${decodedDefault}" | grep -q '://'; then
                    local encodedPrefix renamedDefault="" uriLine
                    encodedPrefix=$(urlEncode "[${serverAlias}] ")
                    while IFS= read -r uriLine; do
                        [[ -z "${uriLine}" ]] && continue
                        if [[ "${uriLine}" == vmess://* ]]; then
                            local vPayload="${uriLine#vmess://}" vMod vJson vNewJson
                            vMod=$((${#vPayload} % 4))
                            if ((vMod == 2)); then
                                vPayload="${vPayload}=="
                            elif ((vMod == 3)); then
                                vPayload="${vPayload}="
                            fi
                            vJson=$(echo "${vPayload}" | base64 -d 2>/dev/null || true)
                            if [[ -n "${vJson}" ]] && vNewJson=$(echo "${vJson}" | jq -c --arg pfx "[${serverAlias}] " '.ps = ($pfx + (.ps // "vmess"))' 2>/dev/null); then
                                uriLine="vmess://$(printf '%s' "${vNewJson}" | base64 | tr -d '\n')"
                            fi
                        elif [[ "${uriLine}" == *"#"* ]]; then
                            local uriBase="${uriLine%#*}" uriFrag="${uriLine##*#}"
                            uriLine="${uriBase}#${encodedPrefix}${uriFrag}"
                        else
                            uriLine="${uriLine}#${encodedPrefix}"
                        fi
                        renamedDefault+="${uriLine}"$'\n'
                    done <<<"${decodedDefault}"
                    printf '%s' "${renamedDefault}" >>"${publishPath}/default/${emailMD5}"
                    echoContent green " ---> 通用订阅 ${remoteUrl} (${serverAlias}) 更新成功"
                else
                    echoContent red " ---> 通用订阅 ${remoteUrl} (${serverAlias}) 解析失败"
                fi
            else
                local encodedEmail encodedAlias escapedEncodedEmail escapedEncodedAlias
                encodedEmail=$(urlEncode "${email}")
                encodedAlias=$(urlEncode "${serverAlias}")
                escapedEncodedEmail=$(escapeSedRegex "${encodedEmail}")
                escapedEncodedAlias=$(escapeSedReplacement "${encodedAlias}")
                if [[ -n "${encodedEmail}" && "${encodedEmail}" != "${email}" ]]; then
                    decodedDefault=$(echo "${decodedDefault}" | sed -e "s|#${escapedEncodedEmail}|#${escapedEncodedEmail}_${escapedEncodedAlias}|g" -e "s|#${escapedEmail}|#${escapedEncodedEmail}_${escapedEncodedAlias}|g")
                else
                    decodedDefault=$(echo "${decodedDefault}" | sed "s|#${escapedEmail}|#${escapedEmail}_${escapedEncodedAlias}|g")
                fi
                echo "${decodedDefault}" >>"${publishPath}/default/${emailMD5}"
                echoContent green " ---> 通用订阅 ${remoteUrl}:${email} 更新成功"
            fi
        else
            echoContent red " ---> 通用订阅 ${remoteUrl} (${serverAlias}) 不存在"
        fi

        local singBoxRemoteFile localMergedTmp localSingBoxFile
        localSingBoxFile="/etc/v2ray-agent/subscribe_local/sing-box/${email}"
        singBoxRemoteFile=$(mktemp) || return 1
        if curl -fsSL --max-time 10 "${subscribeType}://${remoteUrl}/s/sing-box_profiles/${remoteTargetMD5}" -o "${singBoxRemoteFile}" &&
            jq -e 'type == "array"' "${singBoxRemoteFile}" >/dev/null 2>&1; then
            localMergedTmp=$(mktemp "${localSingBoxFile}.XXXXXX") || { rm -f "${singBoxRemoteFile}"; return 1; }
            local jqFilter
            if [[ "${isUrlMode}" == "true" ]]; then
                jqFilter='if (.[0] | type == "array") and (.[1] | type == "array") then (.[0] + (.[1] | map(.tag = ("[" + $alias + "] " + (.tag // "node"))))) else map(.tag = ("[" + $alias + "] " + (.tag // "node"))) end'
            else
                jqFilter='if (.[0] | type == "array") and (.[1] | type == "array") then (.[0] + (.[1] | map(if ((.tag // "") | startswith($email)) then .tag = ($email + "_" + $alias + (.tag[($email | length):])) else . end))) else map(if ((.tag // "") | startswith($email)) then .tag = ($email + "_" + $alias + (.tag[($email | length):])) else . end) end'
            fi
            if [[ -f "${localSingBoxFile}" ]]; then
                jq -s --arg email "${email}" --arg alias "${serverAlias}" "${jqFilter}" "${localSingBoxFile}" "${singBoxRemoteFile}" >"${localMergedTmp}"
            else
                jq --arg email "${email}" --arg alias "${serverAlias}" "${jqFilter}" "${singBoxRemoteFile}" >"${localMergedTmp}"
            fi
            if [[ $? -eq 0 ]] && jq -e 'type == "array"' "${localMergedTmp}" >/dev/null 2>&1; then
                mv -f "${localMergedTmp}" "${localSingBoxFile}"
                echoContent green " ---> sing-box 订阅 ${remoteUrl} (${serverAlias}) 更新成功"
            else
                rm -f "${localMergedTmp}"
                echoContent red " ---> sing-box 订阅 ${remoteUrl} (${serverAlias}) 合并失败，已保留原配置"
            fi
        else
            echoContent red " ---> sing-box 订阅 ${remoteUrl} (${serverAlias}) 不存在或格式错误"
        fi
        rm -f "${singBoxRemoteFile}"

    done < <(grep -v '^$' <"/etc/v2ray-agent/subscribe_remote/remoteSubscribeUrl")
}

# 切换alpn
switchAlpn() {
    readInstallType
    readInstallProtocolType
    readConfigHostPathUUID >/dev/null 2>&1
    echoContent skyBlue "\n功能 1/${totalProgress} : 切换alpn"
    if [[ -z "${frontingType}" || ! -f "${configPath}${frontingType}.json" ]]; then
        echoContent red " ---> 无法读取alpn，请检查是否安装前置协议"
        read -r -p "按回车键返回站点与证书管理..." _
        siteCertMenu
        return 0
    fi
    local alpnPath='.inbounds[0].streamSettings.tlsSettings.alpn'
    if [[ "${coreInstallType}" == "2" ]]; then
        alpnPath='.inbounds[0].tls.alpn'
    fi
    currentAlpn=$(jq -r "${alpnPath}[0] // empty" "${configPath}${frontingType}.json" 2>/dev/null)
    if [[ -z "${currentAlpn}" ]]; then
        echoContent red " ---> 无法读取alpn，请检查是否安装"
        read -r -p "按回车键返回站点与证书管理..." _
        siteCertMenu
        return 0
    fi

    echoContent red "\n=============================================================="
    echoContent green "当前alpn首位为:${currentAlpn}"
    echoContent yellow "  1.当http/1.1首位时，trojan可用，gRPC部分客户端可用【客户端支持手动选择alpn的可用】"
    echoContent yellow "  2.当h2首位时，gRPC可用，trojan部分客户端可用【客户端支持手动选择alpn的可用】"
    echoContent yellow "  3.如客户端不支持手动更换alpn，建议使用此功能更改服务端alpn顺序，来使用相应的协议"
    echoContent red "=============================================================="

    if [[ "${currentAlpn}" == "http/1.1" ]]; then
        echoContent yellow "1.切换alpn h2 首位"
    elif [[ "${currentAlpn}" == "h2" ]]; then
        echoContent yellow "1.切换alpn http/1.1 首位"
    else
        echoContent red '不符合'
    fi
    echoContent skyBlue "0.返回站点与证书管理"
    echoContent red "=============================================================="

    read -r -p "请选择 [0-1]: " selectSwitchAlpnType
    if [[ "${selectSwitchAlpnType}" == "0" || -z "${selectSwitchAlpnType}" ]]; then
        siteCertMenu
        return 0
    elif [[ "${selectSwitchAlpnType}" == "1" && "${currentAlpn}" == "http/1.1" ]]; then
        jqUpdateJsonFile "${configPath}${frontingType}.json" "${alpnPath} = [\"h2\",\"http/1.1\"]" || return 1
    elif [[ "${selectSwitchAlpnType}" == "1" && "${currentAlpn}" == "h2" ]]; then
        jqUpdateJsonFile "${configPath}${frontingType}.json" "${alpnPath} = [\"http/1.1\",\"h2\"]" || return 1
    else
        echoContent red " ---> 选择错误，请输入 0-1"
        switchAlpn 1
        return 0
    fi
    if ! reloadCore; then
        echoContent red " ---> 核心服务重启失败，请检查配置后手动重试"
        read -r -p "按回车键返回站点与证书管理..." _
        siteCertMenu
        return 1
    fi
    read -r -p "按回车键返回站点与证书管理..." _
    siteCertMenu
}

# 初始化realityKey
initRealityKey() {
    echoContent skyBlue "\n生成Reality key\n"
    realityPrivateKey=
    realityPublicKey=
    if [[ "${realityResetKey}" != "true" ]]; then
        if [[ -n "${currentRealityPrivateKey}" && -n "${currentRealityPublicKey}" ]]; then
            realityPrivateKey=${currentRealityPrivateKey}
            realityPublicKey=${currentRealityPublicKey}
        else
            local f kp
            for f in /etc/v2ray-agent/xray/conf/07_VLESS_vision_reality_inbounds.json \
                     /etc/v2ray-agent/xray/conf/08_VLESS_vision_gRPC_inbounds.json \
                     /etc/v2ray-agent/xray/conf/12_VLESS_XHTTP_inbounds.json; do
                if [[ -f "${f}" ]]; then
                    kp=$(jq -r '(.inbounds[]?.streamSettings?.realitySettings? | select(.privateKey != null and .publicKey != null) | "\(.privateKey)|\(.publicKey)") // empty' "${f}" 2>/dev/null | head -n 1)
                    if [[ -n "${kp}" && "${kp}" == *"|"* ]]; then
                        realityPrivateKey="${kp%%|*}"
                        realityPublicKey="${kp#*|}"
                        break
                    fi
                fi
            done
            if [[ -z "${realityPrivateKey}" || -z "${realityPublicKey}" ]]; then
                local sbPriv="" sbPub=""
                for f in /etc/v2ray-agent/sing-box/conf/config/07_VLESS_vision_reality_inbounds.json \
                         /etc/v2ray-agent/sing-box/conf/config/08_VLESS_vision_gRPC_inbounds.json; do
                    if [[ -f "${f}" ]]; then
                        sbPriv=$(jq -r '(.inbounds[]?.tls?.reality?.private_key // empty)' "${f}" 2>/dev/null | head -n 1)
                        [[ -n "${sbPriv}" ]] && break
                    fi
                done
                if [[ -f "/etc/v2ray-agent/sing-box/conf/config/reality_key" ]]; then
                    chmod 600 /etc/v2ray-agent/sing-box/conf/config/reality_key >/dev/null 2>&1 || true
                    sbPub=$(grep -E '^publicKey:' /etc/v2ray-agent/sing-box/conf/config/reality_key | awk -F '[:]' '{print $2}' | head -n 1)
                    [[ -z "${sbPriv}" ]] && sbPriv=$(grep -E '^privateKey:' /etc/v2ray-agent/sing-box/conf/config/reality_key | awk -F '[:]' '{print $2}' | head -n 1)
                fi
                if [[ -n "${sbPriv}" && -n "${sbPub}" && -x "/etc/v2ray-agent/xray/xray" ]]; then
                    local derivedPub
                    derivedPub=$(/etc/v2ray-agent/xray/xray x25519 -i "${sbPriv}" 2>/dev/null | grep -E 'Password|PublicKey' | awk '{print $NF}')
                    if [[ -n "${derivedPub}" && "${derivedPub}" != "${sbPub}" ]]; then
                        echoContent yellow " ---> 检测到 sing-box reality_key 与私钥不匹配，已忽略旧密钥缓存"
                        sbPriv=""
                        sbPub=""
                    fi
                fi
                if [[ -n "${sbPriv}" && -n "${sbPub}" ]]; then
                    realityPrivateKey="${sbPriv}"
                    realityPublicKey="${sbPub}"
                fi
            fi
        fi
        if [[ -n "${realityPrivateKey}" && -n "${realityPublicKey}" ]]; then
            echoContent green " ---> 复用已有 Reality 密钥对 (跨核心保持一致)"
            if [[ "${selectCoreType}" == "2" || "${coreInstallType}" == "2" ]]; then
                mkdir -p /etc/v2ray-agent/sing-box/conf/config
                printf 'publicKey:%s\nprivateKey:%s\n' "${realityPublicKey}" "${realityPrivateKey}" >/etc/v2ray-agent/sing-box/conf/config/reality_key
                chmod 600 /etc/v2ray-agent/sing-box/conf/config/reality_key
            fi
            return 0
        fi
    fi

    if [[ -z "${realityPrivateKey}" ]]; then
        if [[ "${selectCoreType}" == "2" || "${coreInstallType}" == "2" ]]; then
            realityX25519Key=$(/etc/v2ray-agent/sing-box/sing-box generate reality-keypair)
            realityPrivateKey=$(echo "${realityX25519Key}" | head -1 | awk '{print $2}')
            realityPublicKey=$(echo "${realityX25519Key}" | tail -n 1 | awk '{print $2}')
            mkdir -p /etc/v2ray-agent/sing-box/conf/config
            printf 'publicKey:%s\nprivateKey:%s\n' "${realityPublicKey}" "${realityPrivateKey}" >/etc/v2ray-agent/sing-box/conf/config/reality_key
            chmod 600 /etc/v2ray-agent/sing-box/conf/config/reality_key
        else
            while :; do
                read -r -p "请输入Private Key[回车自动生成]:" historyPrivateKey
                if [[ -n "${historyPrivateKey}" ]]; then
                    realityX25519Key=$(/etc/v2ray-agent/xray/xray x25519 -i "${historyPrivateKey}")
                else
                    realityX25519Key=$(/etc/v2ray-agent/xray/xray x25519)
                fi
                realityPrivateKey=$(echo "${realityX25519Key}" | grep "PrivateKey" | awk '{print $2}')
                realityPublicKey=$(echo "${realityX25519Key}" | grep -E "Password|PublicKey" | awk '{print $NF}')
                if [[ -z "${realityPrivateKey}" || -z "${realityPublicKey}" ]]; then
                    echoContent red "输入的Private Key不合法"
                else
                    echoContent green "\n privateKey:${realityPrivateKey}"
                    echoContent green "\n publicKey:${realityPublicKey}"
                    break
                fi
            done
        fi
    fi
}
# 初始化 mldsa65Seed
initRealityMldsa65() {
    echoContent skyBlue "\n生成Reality mldsa65\n"
    if /etc/v2ray-agent/xray/xray tls ping "${realityServerName}:${realityDomainPort}" 2>/dev/null | grep -q "X25519MLKEM768"; then
        length=$(/etc/v2ray-agent/xray/xray tls ping "${realityServerName}:${realityDomainPort}" | grep "Certificate chain's total length:" | awk '{print $5}' | head -1)

        if [[ -n "${length}" ]] && [ "$length" -gt 3500 ]; then
            realityMldsa65Seed=
            realityMldsa65Verify=
            if [[ "${realityResetKey}" != "true" ]]; then
                if [[ -n "${currentRealityMldsa65Seed}" && -z "${lastInstallationConfig}" ]]; then
                    read -r -p "读取到上次安装记录，是否使用上次安装时的Seed/Verify ？[y/n]:" historyMldsa65Status
                    echo
                    if [[ "${historyMldsa65Status}" == "y" ]]; then
                        realityMldsa65Seed=${currentRealityMldsa65Seed}
                        realityMldsa65Verify=${currentRealityMldsa65Verify}
                    fi
                elif [[ -n "${currentRealityMldsa65Seed}" && -n "${lastInstallationConfig}" ]]; then
                    realityMldsa65Seed=${currentRealityMldsa65Seed}
                    realityMldsa65Verify=${currentRealityMldsa65Verify}
                else
                    local f mp
                    for f in /etc/v2ray-agent/xray/conf/07_VLESS_vision_reality_inbounds.json \
                             /etc/v2ray-agent/xray/conf/08_VLESS_vision_gRPC_inbounds.json \
                             /etc/v2ray-agent/xray/conf/12_VLESS_XHTTP_inbounds.json; do
                        if [[ -f "${f}" ]]; then
                            mp=$(jq -r '(.inbounds[]?.streamSettings?.realitySettings? | select(.mldsa65Seed != null and .mldsa65Seed != "" and .mldsa65Verify != null and .mldsa65Verify != "") | "\(.mldsa65Seed)|\(.mldsa65Verify)") // empty' "${f}" 2>/dev/null | head -n 1)
                            if [[ -n "${mp}" && "${mp}" == *"|"* ]]; then
                                realityMldsa65Seed="${mp%%|*}"
                                realityMldsa65Verify="${mp#*|}"
                                echoContent green " ---> 复用已有 Reality ML-DSA-65 密钥对"
                                break
                            fi
                        fi
                    done
                fi
            fi
            if [[ -z "${realityMldsa65Seed}" ]]; then
                #        if [[ "${selectCoreType}" == "2" || "${coreInstallType}" == "2" ]]; then
                #            realityX25519Key=$(/etc/v2ray-agent/sing-box/sing-box generate reality-keypair)
                #            realityPrivateKey=$(echo "${realityX25519Key}" | head -1 | awk '{print $2}')
                #            realityPublicKey=$(echo "${realityX25519Key}" | tail -n 1 | awk '{print $2}')
                #            echo "publicKey:${realityPublicKey}" >/etc/v2ray-agent/sing-box/conf/config/reality_key
                #        else
                realityMldsa65=$(/etc/v2ray-agent/xray/xray mldsa65)
                realityMldsa65Seed=$(echo "${realityMldsa65}" | head -1 | awk '{print $2}')
                realityMldsa65Verify=$(echo "${realityMldsa65}" | tail -n 1 | awk '{print $2}')
                #        fi
            fi
            #    echoContent green "\n Seed:${realityMldsa65Seed}"
            #    echoContent green "\n Verify:${realityMldsa65Verify}"
        else
            echoContent green " 目标域名支持X25519MLKEM768，但是证书的长度不足，忽略ML-DSA-65。"
            echo
        fi
    else
        echoContent green " 目标域名不支持X25519MLKEM768，忽略ML-DSA-65。"
    fi
}
# 检查reality域名是否符合
checkRealityDest() {
    local traceResult=
    traceResult=$(curl -s "https://$(echo "${realityDestDomain}" | cut -d ':' -f 1)/cdn-cgi/trace" | grep "visit_scheme=https")
    if [[ -n "${traceResult}" ]]; then
        echoContent red "\n ---> 禁止使用已启用 Cloudflare 代理的域名。强制使用将导致 VPS 流量被他人滥用，相关后果由您自行承担。\n"
        read -r -p "是否继续 ？[y/n]" setRealityDestStatus
        if [[ "${setRealityDestStatus}" != 'y' ]]; then
            return 1
        fi
        echoContent yellow "\n ---> 忽略风险，继续使用"
    fi
}

# 初始化客户端可用的ServersName
initRealityClientServersName() {
    local realityDestDomainList=
    if [[ "${coreInstallType}" == "1" || "${selectCoreType}" == "1" ]]; then
        realityDestDomainList="www.samsung.com,aws.amazon.com,download-installer.cdn.mozilla.net,addons.mozilla.org,s0.awsstatic.com,d1.awsstatic.com,images-na.ssl-images-amazon.com,m.media-amazon.com,player.live-video.net,one-piece.com,lol.secure.dyn.riotcdn.net,www.lovelive-anime.jp,academy.nvidia.com,dl.google.com,www.google-analytics.com,www.caltech.edu,www.calstatela.edu,www.suny.edu,www.suffolk.edu,www.python.org,vuejs-jp.org,vuejs.org,zh-hk.vuejs.org,react.dev,www.java.com,www.oracle.com,www.mysql.com,www.mongodb.com,redis.io,cname.vercel-dns.com,vercel-dns.com,www.swift.com,academy.nvidia.com,www.swift.com,www.cisco.com,www.asus.com,www.amd.com,www.umcg.nl,www.fom-international.com,www.u-can.co.jp,github.io"
    elif [[ "${coreInstallType}" == "2" || "${selectCoreType}" == "2" ]]; then
        realityDestDomainList="www.samsung.com,aws.amazon.com,download-installer.cdn.mozilla.net,addons.mozilla.org,s0.awsstatic.com,d1.awsstatic.com,images-na.ssl-images-amazon.com,m.media-amazon.com,player.live-video.net,one-piece.com,www.lovelive-anime.jp,academy.nvidia.com,dl.google.com,www.google-analytics.com,www.python.org,vuejs-jp.org,vuejs.org,zh-hk.vuejs.org,react.dev,www.oracle.com,www.mysql.com,www.mongodb.com,cname.vercel-dns.com,vercel-dns.com,www.swift.com,academy.nvidia.com,www.swift.com,www.cisco.com,www.asus.com,www.amd.com,www.fom-international.com,github.io"
    fi
    if [[ "${goldenTrioPreset}" == "true" ]]; then
        if [[ (-n "${domain}" && "${realityServerName}" == "${domain}") || (-n "${currentHost}" && "${realityServerName}" == "${currentHost}") ]]; then
            realityServerName=
            realityDomainPort=
        fi
    fi
    if [[ -n "${realityServerName}" && -z "${lastInstallationConfig}" ]]; then
        if echo ${realityDestDomainList} | grep -q "${realityServerName}"; then
            read -r -p "读取到上次安装设置的Reality域名，是否使用？[y/n]:" realityServerNameStatus
            if [[ "${realityServerNameStatus}" != "y" ]]; then
                realityServerName=
                realityDomainPort=
            fi
        else
            realityServerName=
            realityDomainPort=
        fi
    elif [[ -n "${realityServerName}" && -z "${lastInstallationConfig}" ]]; then
        realityServerName=
        realityDomainPort=
    fi

    if [[ -z "${realityServerName}" ]]; then
        if [[ -n "${domain}" && "${goldenTrioPreset}" != "true" ]]; then
            echo
            read -r -p "是否使用 ${domain} 此域名作为Reality目标域名 ？[y/n]:" realityServerNameCurrentDomainStatus
            if [[ "${realityServerNameCurrentDomainStatus}" == "y" ]]; then
                realityServerName="${domain}"
                if [[ "${selectCoreType}" == "1" ]]; then
                    if [[ -z "${subscribePort}" ]]; then
                        echo
                        installSubscribe
                        readNginxSubscribe
                        realityDomainPort="${subscribePort}"
                    else
                        realityDomainPort="${subscribePort}"
                    fi
                fi
                if [[ "${selectCoreType}" == "2" ]]; then
                    if [[ -z "${subscribePort}" ]]; then
                        echo
                        installSubscribe
                        readNginxSubscribe
                        realityDomainPort="${subscribePort}"
                    else
                        realityDomainPort="${subscribePort}"
                    fi
                fi
            fi
        fi
        if [[ -z "${realityServerName}" ]]; then
            while :; do
                realityDomainPort=443
                echoContent skyBlue "\n================ 配置客户端可用的serverNames ===============\n"
                echoContent yellow "常用推荐 SNI 参考："
                echoContent green  "  1. www.samsung.com"
                echoContent green  "  2. aws.amazon.com"
                echoContent yellow "录入示例: www.samsung.com:443\n"
                read -r -p "请输入目标域名 [1/2 快捷选择，回车随机域名，默认端口443]: " realityServerName
                case "${realityServerName}" in
                1) realityServerName="www.samsung.com" ;;
                2) realityServerName="aws.amazon.com" ;;
                esac
                if [[ -z "${realityServerName}" ]]; then
                    count=$(echo ${realityDestDomainList} | awk -F',' '{print NF}')
                    randomNum=$(randomNum 1 "${count}")

                    realityServerName=$(echo "${realityDestDomainList}" | awk -F ',' -v randomNum="$randomNum" '{print $randomNum}')
                fi
                if echo "${realityServerName}" | grep -q ":"; then
                    realityDomainPort=$(echo "${realityServerName}" | awk -F "[:]" '{print $2}')
                    realityServerName=$(echo "${realityServerName}" | awk -F "[:]" '{print $1}')
                fi
                if ! [[ "${realityServerName}" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$ ]]; then
                    echoContent red " ---> Reality 域名格式不正确: ${realityServerName}"
                    realityServerName=""
                    continue
                fi
                if ! [[ "${realityDomainPort}" =~ ^[0-9]{1,5}$ ]] || ((10#${realityDomainPort} < 1 || 10#${realityDomainPort} > 65535)); then
                    echoContent red " ---> Reality 目标端口必须是 1 到 65535 之间数字: ${realityDomainPort}"
                    realityServerName=""
                    continue
                fi
                realityDomainPort=$((10#${realityDomainPort}))
                break
            done
        fi
    fi

    realityDestDomain="${realityServerName}:${realityDomainPort}"
    echoContent yellow "\n ---> 客户端可用域名: ${realityServerName}:${realityDomainPort}\n"
    if [[ "${coreInstallType}" == "2" || "${selectCoreType}" == "2" ]]; then
        checkRealityDest || return 1
    fi
}
# 初始化reality端口
initXrayRealityPort() {
    if [[ "${goldenTrioPreset}" == "true" ]]; then
        realityPort=443
        handleXray stop >/dev/null 2>&1
        checkPort "${realityPort}"
        allowPort "${realityPort}"
        echoContent yellow "\n ---> [黄金3件套] VLESS+Reality 自动分配端口: TCP ${realityPort}"
        return 0
    fi
    if [[ -n "${xrayVLESSRealityPort}" && -z "${lastInstallationConfig}" ]]; then
        read -r -p "读取到上次安装记录，是否使用上次安装时的端口 ？[y/n]:" historyRealityPortStatus
        if [[ "${historyRealityPortStatus}" == "y" ]]; then
            realityPort=${xrayVLESSRealityPort}
        fi
    elif [[ -n "${xrayVLESSRealityPort}" && -n "${lastInstallationConfig}" ]]; then
        realityPort=${xrayVLESSRealityPort}
    fi

    if [[ -z "${realityPort}" ]]; then
        #        if [[ -n "${port}" ]]; then
        #            read -r -p "是否使用TLS+Vision端口 ？[y/n]:" realityPortTLSVisionStatus
        #            if [[ "${realityPortTLSVisionStatus}" == "y" ]]; then
        #                realityPort=${port}
        #            fi
        #        fi
        #        if [[ -z "${realityPort}" ]]; then
        echoContent yellow "请输入端口[回车随机10000-30000]"

        read -r -p "端口:" realityPort
        if [[ -z "${realityPort}" ]]; then
            realityPort=$((RANDOM % 20001 + 10000))
        fi
        #        fi
        if [[ -n "${realityPort}" && "${xrayVLESSRealityPort}" == "${realityPort}" ]]; then
            handleXray stop
        else
            checkPort "${realityPort}"
        fi
    fi
    if [[ -z "${realityPort}" ]]; then
        initXrayRealityPort
    else
        allowPort "${realityPort}"
        echoContent yellow "\n ---> 端口: ${realityPort}"
    fi

}
# 初始化XHTTP端口
initXrayXHTTPort() {
    if [[ -n "${xrayVLESSRealityXHTTPort}" && -z "${lastInstallationConfig}" ]]; then
        read -r -p "读取到上次安装记录，是否使用上次安装时的端口 ？[y/n]:" historyXHTTPortStatus
        if [[ "${historyXHTTPortStatus}" == "y" ]]; then
            xHTTPort=${xrayVLESSRealityXHTTPort}
        fi
    elif [[ -n "${xrayVLESSRealityXHTTPort}" && -n "${lastInstallationConfig}" ]]; then
        xHTTPort=${xrayVLESSRealityXHTTPort}
    fi

    if [[ -z "${xHTTPort}" ]]; then

        echoContent yellow "请输入端口[回车随机10000-30000]"
        read -r -p "端口:" xHTTPort
        if [[ -z "${xHTTPort}" ]]; then
            xHTTPort=$((RANDOM % 20001 + 10000))
        fi
        if [[ -n "${xHTTPort}" && "${xrayVLESSRealityXHTTPort}" == "${xHTTPort}" ]]; then
            handleXray stop
        else
            checkPort "${xHTTPort}"
        fi
    fi
    if [[ -z "${xHTTPort}" ]]; then
        initXrayXHTTPort
    else
        allowPort "${xHTTPort}"
        allowPort "${xHTTPort}" "udp"
        echoContent yellow "\n ---> 端口: ${xHTTPort}"
    fi
}

# 初始化 XHTTP TLS 公网 TCP 端口
initXrayXHTTPTLSPort() {
    xHTTPTLSPort=
    if [[ -n "${xrayVLESSXHTTPTLSPort}" && -z "${lastInstallationConfig}" ]]; then
        read -r -p "读取到上次安装记录，是否使用上次安装时的端口？[y/n]:" historyXHTTPTLSPortStatus
        echo
        [[ "${historyXHTTPTLSPortStatus}" == "y" ]] && xHTTPTLSPort=${xrayVLESSXHTTPTLSPort}
    elif [[ -n "${xrayVLESSXHTTPTLSPort}" && -n "${lastInstallationConfig}" ]]; then
        xHTTPTLSPort=${xrayVLESSXHTTPTLSPort}
    fi
    if [[ -z "${xHTTPTLSPort}" ]]; then
        read -r -p "请输入XHTTP TLS公网TCP端口[回车随机10000-30000]:" xHTTPTLSPort
    fi
    if [[ -z "${xHTTPTLSPort}" ]]; then
        local attempts=0
        local randomPortFound=false
        while ((attempts < 20)); do
            xHTTPTLSPort=$((RANDOM % 20001 + 10000))
            if isValidXHTTPTLSPort "${xHTTPTLSPort}" && checkPort "${xHTTPTLSPort}" transaction; then
                randomPortFound=true
                break
            fi
            attempts=$((attempts + 1))
            xHTTPTLSPort=
        done
        if [[ "${randomPortFound}" != true ]]; then
            echoContent red " ---> 随机XHTTP TLS端口均已被占用"
            return 1
        fi
    fi
    if ! isValidXHTTPTLSPort "${xHTTPTLSPort}"; then
        echoContent red " ---> XHTTP TLS端口输入错误"
        return 1
    fi
    checkPort "${xHTTPTLSPort}" transaction || return 1
    allowPort "${xHTTPTLSPort}"
    echoContent yellow "\n ---> XHTTP TLS端口: ${xHTTPTLSPort}"
}

# reality管理
manageReality() {
    readInstallType
    readInstallProtocolType
    readConfigHostPathUUID
    readCustomPort
    readSingBoxConfig

    if ! echo "${currentInstallProtocolType}" | grep -q -E "7,|8,|12," || [[ -z "${coreInstallType}" ]]; then
        echoContent red "\n ---> 未检测到已安装的 Reality 协议！"
        read -r -p "按回车键返回协议与端口管理..." _
        protocolPortMenu
        return 0
    fi

    # 提取当前 SNI 与 Target
    local curSni="" curTargetPort="443" curPublicKey=""
    if [[ "${coreInstallType}" == "1" && -f "${configPath}07_VLESS_vision_reality_inbounds.json" ]]; then
        curSni=$(jq -r '.inbounds[1].streamSettings.realitySettings.serverNames[0] // empty' "${configPath}07_VLESS_vision_reality_inbounds.json")
        local tStr
        tStr=$(jq -r '.inbounds[1].streamSettings.realitySettings.target // empty' "${configPath}07_VLESS_vision_reality_inbounds.json")
        [[ -n "${tStr}" ]] && curTargetPort=$(echo "${tStr}" | awk -F '[:]' '{print $2}')
        curPublicKey=$(jq -r '.inbounds[1].streamSettings.realitySettings.publicKey // empty' "${configPath}07_VLESS_vision_reality_inbounds.json")
    elif [[ "${coreInstallType}" == "1" && -f "${configPath}08_VLESS_vision_gRPC_inbounds.json" ]]; then
        curSni=$(jq -r '.inbounds[0].streamSettings.realitySettings.serverNames[0] // empty' "${configPath}08_VLESS_vision_gRPC_inbounds.json")
        local tStr
        tStr=$(jq -r '.inbounds[0].streamSettings.realitySettings.target // empty' "${configPath}08_VLESS_vision_gRPC_inbounds.json")
        [[ -n "${tStr}" ]] && curTargetPort=$(echo "${tStr}" | awk -F '[:]' '{print $2}')
        curPublicKey=$(jq -r '.inbounds[0].streamSettings.realitySettings.publicKey // empty' "${configPath}08_VLESS_vision_gRPC_inbounds.json")
    elif [[ "${coreInstallType}" == "1" && -f "${configPath}12_VLESS_XHTTP_inbounds.json" ]]; then
        curSni=$(jq -r '.inbounds[0].streamSettings.realitySettings.serverNames[0] // empty' "${configPath}12_VLESS_XHTTP_inbounds.json")
        local tStr
        tStr=$(jq -r '.inbounds[0].streamSettings.realitySettings.target // empty' "${configPath}12_VLESS_XHTTP_inbounds.json")
        [[ -n "${tStr}" ]] && curTargetPort=$(echo "${tStr}" | awk -F '[:]' '{print $2}')
        curPublicKey=$(jq -r '.inbounds[0].streamSettings.realitySettings.publicKey // empty' "${configPath}12_VLESS_XHTTP_inbounds.json")
    elif [[ -f "${singBoxConfigPath}07_VLESS_vision_reality_inbounds.json" ]]; then
        curSni=$(jq -r '.inbounds[0].tls.server_name // empty' "${singBoxConfigPath}07_VLESS_vision_reality_inbounds.json")
        curTargetPort=$(jq -r '.inbounds[0].tls.reality.handshake.server_port // 443' "${singBoxConfigPath}07_VLESS_vision_reality_inbounds.json")
        curPublicKey="${singBoxVLESSRealityPublicKey}"
    elif [[ -f "${singBoxConfigPath}08_VLESS_vision_gRPC_inbounds.json" ]]; then
        curSni=$(jq -r '.inbounds[0].tls.server_name // empty' "${singBoxConfigPath}08_VLESS_vision_gRPC_inbounds.json")
        curTargetPort=$(jq -r '.inbounds[0].tls.reality.handshake.server_port // 443' "${singBoxConfigPath}08_VLESS_vision_gRPC_inbounds.json")
        curPublicKey="${singBoxVLESSRealitygRPCPublicKey}"
    fi

    echoContent skyBlue "\n=========================== REALITY 管理 ==========================="
    echoContent yellow "当前 Reality 配置概览："
    echoContent green  "  - 伪装域名 (SNI)   : ${curSni:-未知}"
    echoContent green  "  - 目标端口 (Target): ${curTargetPort:-443}"
    [[ -n "${curPublicKey}" ]] && echoContent green "  - 公钥 (PublicKey) : ${curPublicKey}"
    echoContent red "===================================================================="
    echoContent yellow "1. 更换伪装域名 (SNI)"
    echoContent yellow "2. 完整重新配置 Reality (重新生成密钥/配置)"
    echoContent skyBlue "0. 返回协议与端口管理"
    echoContent red "===================================================================="

    local selectRealityManageType
    read -r -p "请选择 [0-2]: " selectRealityManageType

    case "${selectRealityManageType}" in
    0 | "")
        protocolPortMenu
        return 0
        ;;
    1)
        echoContent skyBlue "\n----------------------- 更换伪装域名 (SNI) -----------------------"
        echoContent yellow "常用推荐 SNI 参考："
        echoContent green  "  1. www.samsung.com"
        echoContent green  "  2. aws.amazon.com"
        echo
        local newSni
        read -r -p "请输入新的伪装域名 [直接输入数字 1-2 可快速选择，也可输入自定义域名]: " newSni

        case "${newSni}" in
        1) newSni="www.samsung.com" ;;
        2) newSni="aws.amazon.com" ;;
        esac

        if [[ -z "${newSni}" ]]; then
            echoContent red " ---> 伪装域名不能为空！"
            read -r -p "按回车键返回 REALITY 管理..." _
            manageReality 1
            return 0
        fi

        # 域名合法性粗校验
        if ! [[ "${newSni}" =~ ^[a-zA-Z0-9][-a-zA-Z0-9.]*\.[a-zA-Z]{2,}$ ]]; then
            echoContent red " ---> 域名格式不正确: ${newSni}"
            read -r -p "按回车键返回 REALITY 管理..." _
            manageReality 1
            return 0
        fi

        local newTargetPort
        read -r -p "请输入目标回落端口 [回车默认 443]: " newTargetPort
        newTargetPort=${newTargetPort:-443}
        if ! [[ "${newTargetPort}" =~ ^[0-9]{1,5}$ ]] || ((newTargetPort < 1 || newTargetPort > 65535)); then
            echoContent red " ---> 目标端口必须是 1 到 65535 之间数字！"
            read -r -p "按回车键返回 REALITY 管理..." _
            manageReality 1
            return 0
        fi

        echoContent skyBlue "\n ---> 正在检查本机 Reality 配置文件..."
        local target="${newSni}:${newTargetPort}"
        local -a rLabels=() rFiles=() rKinds=()
        if [[ "${coreInstallType}" == "1" && -f "${configPath}07_VLESS_vision_reality_inbounds.json" ]]; then
            rLabels+=("Xray VLESS Reality (Vision)"); rFiles+=("${configPath}07_VLESS_vision_reality_inbounds.json"); rKinds+=("xray_std")
        fi
        if [[ "${coreInstallType}" == "1" && -f "${configPath}08_VLESS_vision_gRPC_inbounds.json" ]]; then
            rLabels+=("Xray VLESS Reality (gRPC)"); rFiles+=("${configPath}08_VLESS_vision_gRPC_inbounds.json"); rKinds+=("xray_std")
        fi
        if [[ "${coreInstallType}" == "1" && -f "${configPath}12_VLESS_XHTTP_inbounds.json" ]]; then
            rLabels+=("Xray VLESS Reality (XHTTP)"); rFiles+=("${configPath}12_VLESS_XHTTP_inbounds.json"); rKinds+=("xray_xhttp")
        fi
        if [[ -f "${singBoxConfigPath}07_VLESS_vision_reality_inbounds.json" ]]; then
            rLabels+=("sing-box VLESS Reality (Vision)"); rFiles+=("${singBoxConfigPath}07_VLESS_vision_reality_inbounds.json"); rKinds+=("sb_std")
        fi
        if [[ -f "${singBoxConfigPath}08_VLESS_vision_gRPC_inbounds.json" ]]; then
            rLabels+=("sing-box VLESS Reality (gRPC)"); rFiles+=("${singBoxConfigPath}08_VLESS_vision_gRPC_inbounds.json"); rKinds+=("sb_std")
        fi

        local rCount=${#rFiles[@]} selectedRLine=0 ri
        if ((rCount == 0)); then
            echoContent red " ---> 未找到可用的 Reality 入站配置文件"
            read -r -p "按回车键返回 REALITY 管理..." _
            manageReality 1
            return 0
        fi
        if ((rCount > 1)); then
            echoContent yellow "\n检测到多个 Reality 入站配置，请选择要更换 SNI 的目标："
            echoContent green  "  0. 全部统一修改为 ${newSni}"
            for ((ri = 0; ri < rCount; ri++)); do
                echoContent yellow "  $((ri + 1)). 仅修改 ${rLabels[ri]}"
            done
            read -r -p "请选择 [0-${rCount}，回车取消]: " selectedRLine
            if [[ -z "${selectedRLine}" ]]; then
                manageReality 1
                return 0
            fi
            if ! [[ "${selectedRLine}" =~ ^[0-9]+$ ]] || ((selectedRLine > rCount)); then
                echoContent red " ---> 输入编号无效"
                read -r -p "按回车键返回 REALITY 管理..." _
                manageReality 1
                return 0
            fi
        fi

        local writeFailed=0
        for ((ri = 0; ri < rCount; ri++)); do
            if ((selectedRLine != 0 && selectedRLine != ri + 1)); then
                continue
            fi
            local file="${rFiles[ri]}" kind="${rKinds[ri]}"
            case "${kind}" in
            xray_std)
                if ! (jq --arg sni "${newSni}" --arg target "${target}" \
                    '.inbounds |= map(if .streamSettings.realitySettings then .streamSettings.realitySettings.serverNames = [$sni] | .streamSettings.realitySettings.target = $target else . end)' \
                    "${file}" >"${file}.tmp" && mv -f "${file}.tmp" "${file}"); then
                    rm -f "${file}.tmp"
                    echoContent red " ---> SNI 写入失败: ${file}"
                    writeFailed=1
                fi
                ;;
            xray_xhttp)
                if ! (jq --arg sni "${newSni}" --arg target "${target}" \
                    '.inbounds |= map((if .streamSettings.realitySettings then .streamSettings.realitySettings.serverNames = [$sni] | .streamSettings.realitySettings.target = $target else . end) | (if .streamSettings.xhttpSettings then .streamSettings.xhttpSettings.host = $sni else . end))' \
                    "${file}" >"${file}.tmp" && mv -f "${file}.tmp" "${file}"); then
                    rm -f "${file}.tmp"
                    echoContent red " ---> SNI 写入失败: ${file}"
                    writeFailed=1
                fi
                ;;
            sb_std)
                if ! (jq --arg sni "${newSni}" --argjson port "${newTargetPort}" \
                    '.inbounds |= map(if .tls.reality then .tls.server_name = $sni | .tls.reality.handshake.server = $sni | .tls.reality.handshake.server_port = $port else . end)' \
                    "${file}" >"${file}.tmp" && mv -f "${file}.tmp" "${file}"); then
                    rm -f "${file}.tmp"
                    echoContent red " ---> SNI 写入失败: ${file}"
                    writeFailed=1
                fi
                ;;
            esac
        done
        if ((writeFailed != 0)); then
            echoContent red " ---> 部分或全部 SNI 配置写入失败，已终止重启与订阅同步"
            read -r -p "按回车键返回 REALITY 管理..." _
            manageReality 1
            return 0
        fi
        if [[ "${coreInstallType}" == "1" ]]; then
            if ! ensureXrayBaseRoutingRules "${configPath}09_routing.json"; then
                echoContent red " ---> Xray 路由 SNI 同步失败，已终止重启与订阅同步"
                read -r -p "按回车键返回 REALITY 管理..." _
                manageReality 1
                return 1
            fi
        fi

        echoContent skyBlue " ---> 正在重启服务并同步更新订阅..."
        if ! reloadCore transaction; then
            echoContent red " ---> 核心服务重启失败，请检查配置后手动重试"
            read -r -p "按回车键返回 REALITY 管理..." _
            manageReality 1
            return 0
        fi
        readInstallType
        readInstallProtocolType
        readConfigHostPathUUID
        readCustomPort
        readSingBoxConfig
        readNginxSubscribe
        if [[ -n "${subscribePort}" && -s "/etc/v2ray-agent/subscribe_local/subscribeSalt" ]]; then
            subscribe false false >/dev/null 2>&1
        fi

        echoContent green "\n================================================================"
        echoContent green " ---> 成功！Reality 伪装域名已更改为: ${newSni} (目标: ${target})"
        echoContent green " ---> 服务已重启，订阅已自动同步更新！"
        echoContent yellow " ---> 请在客户端（v2rayNG / Clash）点击【更新订阅】即可立即生效。"
        echoContent green "================================================================\n"
        read -r -p "按回车键返回 REALITY 管理..." _
        manageReality 1
        ;;
    2)
        local confirmReset=""
        echoContent red "\n  ! 警告：重新生成 Reality 密钥对后，旧客户端将立即失效并需重新更新订阅！"
        read -r -p "  确认重新生成 Reality 密钥与配置？[y/n]: " confirmReset
        if [[ "${confirmReset}" != "y" ]]; then
            echoContent green " ---> 已取消重置"
            read -r -p "按回车键返回 REALITY 管理..." _
            manageReality 1
            return 0
        fi
        selectCustomInstallType=""
        realityResetKey=true
        if [[ "${coreInstallType}" == "1" ]]; then
            if echo "${currentInstallProtocolType}" | grep -q ",7," || [[ -f "${configPath}07_VLESS_vision_reality_inbounds.json" ]]; then
                selectCustomInstallType=",7,"
            fi
            if echo "${currentInstallProtocolType}" | grep -q ",8," || [[ -f "${configPath}08_VLESS_vision_gRPC_inbounds.json" ]]; then
                selectCustomInstallType="${selectCustomInstallType},8,"
            fi
            if echo "${currentInstallProtocolType}" | grep -q ",12," || [[ -f "${configPath}12_VLESS_XHTTP_inbounds.json" ]]; then
                selectCustomInstallType="${selectCustomInstallType},12,"
            fi
            [[ -z "${selectCustomInstallType}" ]] && selectCustomInstallType=",7,"
            initXrayConfig custom 1 true || {
                realityResetKey=false
                echoContent red " ---> 重置 Reality 配置失败"
                read -r -p "按回车键返回 REALITY 管理..." _
                manageReality 1
                return 0
            }
        elif [[ "${coreInstallType}" == "2" ]]; then
            if echo "${currentInstallProtocolType}" | grep -q ",7," || [[ -f "${singBoxConfigPath}07_VLESS_vision_reality_inbounds.json" ]]; then
                selectCustomInstallType=",7,"
            fi
            if echo "${currentInstallProtocolType}" | grep -q ",8," || [[ -f "${singBoxConfigPath}08_VLESS_vision_gRPC_inbounds.json" ]]; then
                selectCustomInstallType="${selectCustomInstallType},8,"
            fi
            [[ -z "${selectCustomInstallType}" ]] && selectCustomInstallType=",7,"
            initSingBoxConfig custom 1 true || {
                realityResetKey=false
                echoContent red " ---> 重置 Reality 配置失败"
                read -r -p "按回车键返回 REALITY 管理..." _
                manageReality 1
                return 0
            }
        fi
        realityResetKey=false
        if ! reloadCore transaction; then
            echoContent red " ---> Reality 配置已重置，但核心重启失败，请检查配置"
            read -r -p "按回车键返回 REALITY 管理..." _
            manageReality 1
            return 0
        fi
        subscribe false || echoContent yellow " ---> 订阅刷新未完成，请稍后手动更新"
        read -r -p "按回车键返回 REALITY 管理..." _
        manageReality 1
        ;;
    *)
        echoContent red " ---> 输入无效，请输入 0-2"
        manageReality 1
        ;;
    esac
}

# 安装reality scanner
installRealityScanner() {
    if [[ ! -f "/etc/v2ray-agent/xray/reality_scan/RealiTLScanner-linux-64" ]]; then
        version=$(curl -fsSL https://api.github.com/repos/XTLS/RealiTLScanner/releases?per_page=1 | jq -r '.[0].tag_name // empty')
        if [[ -z "${version}" ]]; then
            echoContent red " ---> 获取 RealiTLScanner 最新版本失败"
            return 1
        fi
        mkdir -p /etc/v2ray-agent/xray/reality_scan/
        if ! wget -c -q -P /etc/v2ray-agent/xray/reality_scan/ "https://github.com/XTLS/RealiTLScanner/releases/download/${version}/RealiTLScanner-linux-64"; then
            echoContent red " ---> RealiTLScanner 下载失败"
            return 1
        fi
        chmod 755 /etc/v2ray-agent/xray/reality_scan/RealiTLScanner-linux-64
    fi
}
# reality scanner
realityScanner() {
    echoContent skyBlue "\n进度 1/1 : 扫描Reality域名"
    echoContent red "\n=============================================================="
    echoContent yellow "# 注意事项"
    echoContent yellow "扫描完成后，请自行检查扫描网站结果内容是否合规，需个人承担风险"
    echoContent red "某些IDC不允许扫描操作，比如搬瓦工，其中风险请自行承担\n"
    echoContent yellow "1.扫描IPv4"
    echoContent yellow "2.扫描IPv6"
    echoContent red "=============================================================="
    read -r -p "请选择:" realityScannerStatus
    local type=
    if [[ "${realityScannerStatus}" == "1" ]]; then
        type=4
    elif [[ "${realityScannerStatus}" == "2" ]]; then
        type=6
    fi

    read -r -p "某些IDC不允许扫描操作，比如搬瓦工，其中风险请自行承担，是否继续？[y/n]:" scanStatus

    if [[ "${scanStatus}" != "y" ]]; then
        return 0
    fi

    publicIP=$(getPublicIP "${type}")
    echoContent yellow "IP:${publicIP}"
    if [[ -z "${publicIP}" ]]; then
        echoContent red " ---> 无法获取IP"
        return 1
    fi

    read -r -p "IP是否正确？[y/n]:" ipStatus
    if [[ "${ipStatus}" == "y" ]]; then
        echoContent yellow "结果存储在 /etc/v2ray-agent/xray/reality_scan/result.log 文件中\n"
        /etc/v2ray-agent/xray/reality_scan/RealiTLScanner-linux-64 -addr "${publicIP}" | tee /etc/v2ray-agent/xray/reality_scan/result.log
    else
        echoContent red " ---> 无法读取正确IP"
    fi
}
# tuic管理
manageTuic() {
    readInstallType
    readInstallProtocolType
    echoContent skyBlue "\n========================= TUIC 协议管理 ========================="
    local tuicStatus=
    if [[ -n "${singBoxConfigPath}" ]] && [[ -f "/etc/v2ray-agent/sing-box/conf/config/09_tuic_inbounds.json" ]]; then
        echoContent green "  当前状态 : 已安装 (基于 sing-box 内核)"
        echoContent red "================================================================"
        echoContent yellow "  1. 重新安装 TUIC"
        echoContent yellow "  2. 卸载 TUIC"
        echoContent yellow "  3. TUIC 端口跳跃管理"
        tuicStatus=true
    else
        echoContent yellow "  当前状态 : 未安装 (依赖 sing-box 内核)"
        echoContent red "================================================================"
        echoContent yellow "  1. 安装 TUIC"
    fi
    echoContent skyBlue "  0. 返回协议与端口管理"
    echoContent red "================================================================"
    read -r -p "请选择: " installTuicStatus
    if [[ "${installTuicStatus}" == "0" || -z "${installTuicStatus}" ]]; then
        protocolPortMenu
    elif [[ "${installTuicStatus}" == "1" ]]; then
        singBoxTuicInstall
        read -r -p "按回车键返回 TUIC 协议管理..." _
        manageTuic
    elif [[ "${installTuicStatus}" == "2" && "${tuicStatus}" == "true" ]]; then
        unInstallSingBox tuic
        read -r -p "按回车键返回 TUIC 协议管理..." _
        manageTuic
    elif [[ "${installTuicStatus}" == "3" && "${tuicStatus}" == "true" ]]; then
        portHoppingMenu tuic
    else
        echoContent red " ---> 输入无效，请重新选择"
        manageTuic
    fi
}
# sing-box log日志
singBoxLog() {
    cat <<EOF >/etc/v2ray-agent/sing-box/conf/config/log.json
{
  "log": {
    "disabled": $1,
    "level": "debug",
    "output": "/etc/v2ray-agent/sing-box/conf/box.log",
    "timestamp": true
  }
}
EOF

    if [[ -f /etc/v2ray-agent/sing-box/conf/config/00_socks5_guard.json ]]; then
        singBoxMergeConfig preserve || return 1
        socks5SingBoxService stop && socks5SingBoxService start
    else
        handleSingBox stop
        handleSingBox start
    fi
}

# sing-box 版本管理
singBoxVersionManageMenu() {
    if [[ -z "${singBoxConfigPath}" ]]; then
        echoContent red "\n ---> 未检测到 sing-box 安装目录，请先安装 sing-box"
        read -r -p "按回车键返回核心服务管理..." _
        coreVersionManageMenu 1
        return 0
    fi
    local sbVer=""
    if [[ -x "/etc/v2ray-agent/sing-box/sing-box" ]]; then
        sbVer=$(/etc/v2ray-agent/sing-box/sing-box version 2>/dev/null | head -n 1 | awk '{print $3}')
    fi
    echoContent skyBlue "\n======================== sing-box 管理 ========================"
    [[ -n "${sbVer}" ]] && echoContent green "  当前版本 : ${sbVer}"
    echoContent red "================================================================"
    echoContent yellow "  1. 升级 sing-box 正式版 (Stable)"
    echoContent yellow "  2. 升级 sing-box 预览版 (Pre-release / 1.15+)"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent yellow "  3. 关闭 sing-box"
    echoContent yellow "  4. 启动 sing-box"
    echoContent yellow "  5. 重启 sing-box"
    echoContent skyBlue "----------------------------------------------------------------"
    local logStatus=
    if [[ -n "${singBoxConfigPath}" && -f "${singBoxConfigPath}log.json" && "$(jq -r .log.disabled "${singBoxConfigPath}log.json")" == "false" ]]; then
        echoContent yellow "  6. 关闭调试日志"
        logStatus=true
    else
        echoContent yellow "  6. 启用调试日志"
        logStatus=false
    fi

    echoContent yellow "  7. 实时查看日志"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent skyBlue "  0. 返回核心服务管理"
    echoContent red "================================================================"

    read -r -p "请选择 [0-7]: " selectSingBoxType
    if [[ "${selectSingBoxType}" == "0" || -z "${selectSingBoxType}" ]]; then
        coreVersionManageMenu 1
        return 0
    fi
    if [[ ! -f "${singBoxConfigPath}../box.log" ]]; then
        touch "${singBoxConfigPath}../box.log" >/dev/null 2>&1
    fi
    if [[ -f "${singBoxConfigPath}00_socks5_guard.json" ]]; then
        case "${selectSingBoxType}" in
        3)
            socks5SingBoxService stop
            read -r -p "按回车键返回 sing-box 管理..." _
            singBoxVersionManageMenu 1
            return 0
            ;;
        4 | 5)
            /etc/v2ray-agent/sing-box/sing-box check -c /etc/v2ray-agent/sing-box/conf/config.json || return 1
            if [[ "${selectSingBoxType}" == 5 ]]; then socks5SingBoxService stop || return 1; fi
            socks5SingBoxService start || return 1
            sleep 1
            socks5SingBoxService status
            read -r -p "按回车键返回 sing-box 管理..." _
            singBoxVersionManageMenu 1
            return 0
            ;;
        esac
    fi
    if [[ "${selectSingBoxType}" == "1" ]]; then
        prereleaseStatus=false
        installSingBox 1 false force || return 1
        if [[ -f "${singBoxConfigPath}00_socks5_guard.json" ]]; then
            singBoxMergeConfig preserve || return 1
            socks5SingBoxService stop && socks5SingBoxService start
        else
            handleSingBox stop
            handleSingBox start
        fi
        read -r -p "按回车键返回 sing-box 管理..." _
        singBoxVersionManageMenu 1
    elif [[ "${selectSingBoxType}" == "2" ]]; then
        prereleaseStatus=true
        installSingBox 1 true force || return 1
        if [[ -f "${singBoxConfigPath}00_socks5_guard.json" ]]; then
            singBoxMergeConfig preserve || return 1
            socks5SingBoxService stop && socks5SingBoxService start
        else
            handleSingBox stop
            handleSingBox start
        fi
        read -r -p "按回车键返回 sing-box 管理..." _
        singBoxVersionManageMenu 1
    elif [[ "${selectSingBoxType}" == "3" ]]; then
        handleSingBox stop
        read -r -p "按回车键返回 sing-box 管理..." _
        singBoxVersionManageMenu 1
    elif [[ "${selectSingBoxType}" == "4" ]]; then
        handleSingBox start
        read -r -p "按回车键返回 sing-box 管理..." _
        singBoxVersionManageMenu 1
    elif [[ "${selectSingBoxType}" == "5" ]]; then
        handleSingBox stop
        handleSingBox start
        read -r -p "按回车键返回 sing-box 管理..." _
        singBoxVersionManageMenu 1
    elif [[ "${selectSingBoxType}" == "6" ]]; then
        singBoxLog ${logStatus}
        if [[ "${logStatus}" == "false" ]]; then
            tail -f "${singBoxConfigPath}../box.log"
        else
            read -r -p "按回车键返回 sing-box 管理..." _
            singBoxVersionManageMenu 1
        fi
    elif [[ "${selectSingBoxType}" == "7" ]]; then
        tail -f "${singBoxConfigPath}../box.log"
    else
        echoContent red " ---> 输入编号无效，请重新输入 [0-7]"
        singBoxVersionManageMenu 1
    fi
}

# 节点部署与重装子菜单
deployNodeMenu() {
    echoContent skyBlue "\n======================= 节点部署与重装 ======================="
    echoContent green  "  1. 黄金抗封锁 3 件套 [推荐] (Reality + Hy2 + Vision 零冲突预设)"
    echoContent yellow "  2. 一键无域名安装         (Reality 免域名极速部署)"
    if [[ -n "${coreInstallType}" ]]; then
        echoContent yellow "  3. 重新完整安装           (带域名全套协议)"
    else
        echoContent yellow "  3. 完整安装               (带域名全套协议)"
    fi
    echoContent yellow "  4. 自定义组合安装         (按需勾选指定协议)"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent skyBlue "  0. 返回主菜单"
    echoContent red "================================================================"
    local selDeploy
    read -r -p "请选择 [0-4]: " selDeploy
    case "${selDeploy}" in
    1) installGoldenTrio ;;
    2)
        selectInstallType=3
        selectCoreInstall
        ;;
    3)
        selectInstallType=1
        selectCoreInstall
        ;;
    4)
        selectInstallType=2
        selectCoreInstall
        ;;
    0 | "") menu ;;
    *)
        echoContent red " ---> 输入编号无效，请重新输入 [0-4]"
        deployNodeMenu
        ;;
    esac
}

# 协议与端口管理子菜单
protocolPortMenu() {
    readInstallType
    readInstallProtocolType
    echoContent skyBlue "\n======================= 协议与端口管理 ======================="
    echoContent yellow "  1. 端口管理       (全协议端口修改 / 防火墙联动 / 订阅刷新)"
    echoContent yellow "  2. REALITY 管理   (一键更换伪装域名 SNI / 密钥重置)"
    echoContent yellow "  3. Hysteria2 管理 (端口跳跃 / 带宽与纯 BBR 切换)"
    echoContent yellow "  4. TUIC 协议管理  (安装 / 卸载 / 端口跳跃)"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent skyBlue "  0. 返回主菜单"
    echoContent red "================================================================"
    local selProto
    read -r -p "请选择 [0-4]: " selProto
    case "${selProto}" in
    1) portManagement ;;
    2) manageReality 1 ;;
    3) manageHysteriaPortHopping ;;
    4) manageTuic ;;
    0 | "") menu ;;
    *)
        echoContent red " ---> 输入编号无效，请重新输入 [0-4]"
        protocolPortMenu
        ;;
    esac
}

# 站点与证书管理综合菜单
siteCertMenu() {
    readInstallType
    readInstallProtocolType
    echoContent skyBlue "\n======================= 站点与证书管理 ======================="
    echoContent yellow "  1. SSL 证书管理   (手动更新证书 / 切换证书机构)"
    echoContent yellow "  2. CDN 优选节点   (添加/管理 Cloudflare 等优选域名或 IP)"
    echoContent yellow "  3. 切换 TLS ALPN  (自定义 ALPN 协商策略)"
    echoContent yellow "  4. 更换伪装站点   (10 款内置静态模板 / 302 跳转)"
    echoContent yellow "  5. BT 与高危端口  (封禁 BT 下载与高危端口)"
    echoContent yellow "  6. 域名黑名单     (访问控制与域名屏蔽管理)"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent skyBlue "  0. 返回主菜单"
    echoContent red "================================================================"
    local selSiteCert
    read -r -p "请选择 [0-6]: " selSiteCert
    case "${selSiteCert}" in
    1)
        renewalTLS 1
        read -r -p "按回车键返回站点与证书管理..." _
        siteCertMenu
        ;;
    2) manageCDN 1 ;;
    3) switchAlpn 1 ;;
    4) updateNginxBlog 1 ;;
    5) btTools 1 ;;
    6) blacklist 1 ;;
    0 | "") menu ;;
    *)
        echoContent red " ---> 输入编号无效，请重新输入 [0-6]"
        siteCertMenu
        ;;
    esac
}

# 脚本更新与卸载子菜单
scriptMaintainMenu() {
    echoContent skyBlue "\n======================= 脚本更新与卸载 ======================="
    echoContent yellow "  1. 更新管理脚本   (从 GitHub 同步最新版本)"
    echoContent red    "  2. 卸载管理脚本   (彻底清理所有服务与配置)"
    echoContent skyBlue "----------------------------------------------------------------"
    echoContent skyBlue "  0. 返回主菜单"
    echoContent red "================================================================"
    local selMaint
    read -r -p "请选择 [0-2]: " selMaint
    case "${selMaint}" in
    1) updateV2RayAgent 1 ;;
    2) unInstall 1 ;;
    0 | "") menu ;;
    *)
        echoContent red " ---> 输入编号无效，请重新输入 [0-2]"
        scriptMaintainMenu
        ;;
    esac
}

# 主菜单
menu() {
    cd "$HOME" || exit
    crossCoreConfirmed=false
    readInstallType
    readInstallProtocolType
    readConfigHostPathUUID >/dev/null 2>&1
    readCustomPort >/dev/null 2>&1
    readSingBoxConfig >/dev/null 2>&1

    echoContent skyBlue "\n╭──────────────────────────────────────────────────────────────╮"
    echoContent green   "│  v2ray-agent (修改版) - v3.5.42-pr17        快捷命令: vasma  │"
    echoContent skyBlue "╰──────────────────────────────────────────────────────────────╯"
    showInstallStatus
    checkWgetShowProgress
    echoContent skyBlue "────────────────────────────────────────────────────────────────"
    echoContent skyBlue "  [部署与账号]"
    echoContent yellow "    1. 节点部署与重装  (黄金3件套 / 无域名Reality / 完整 / 自定义)"
    echoContent yellow "    2. 账号与订阅管理  (查看节点 / 订阅链接 / 多用户)"
    echoContent skyBlue "\n  [协议与网络]"
    echoContent yellow "    3. 协议与端口管理  (全协议改端口 / Reality SNI / Hy2带宽与BBR / TUIC)"
    echoContent yellow "    4. 智能分流与落地  (WARP / IPv6 / Socks5落地 / DNS)"
    echoContent yellow "    5. 站点与证书管理  (SSL证书 / CDN优选 / 伪装站 / 禁BT与黑名单)"
    echoContent skyBlue "\n  [运维与诊断]"
    echoContent green  "    6. 节点健康自检    (端口实测 / BBR / 证书 / Reality SNI探活)"
    echoContent yellow "    7. 核心与日志管理  (Xray / sing-box 升级 / 切换核心 / 调试日志)"
    echoContent yellow "    8. BBR 与系统调优  (安装原版 BBR+FQ / Swap / DD 脚本)"
    echoContent yellow "    9. 脚本更新与卸载  (同步最新版 / 彻底清理)"
    echoContent skyBlue "────────────────────────────────────────────────────────────────"
    echoContent skyBlue "    0. 退出脚本"
    echoContent red "================================================================"
    mkdirTools
    aliasInstall
    read -r -p "请输入选项编号 [0-9]: " selectInstallType
    case ${selectInstallType} in
    0 | "")
        exit 0
        ;;
    1)
        deployNodeMenu
        ;;
    2)
        manageAccount 1
        ;;
    3)
        protocolPortMenu
        ;;
    4)
        routingToolsMenu 1
        ;;
    5)
        siteCertMenu
        ;;
    6)
        nodeHealthCheck
        ;;
    7)
        coreVersionManageMenu 1
        ;;
    8)
        bbrInstall
        ;;
    9)
        scriptMaintainMenu
        ;;
    *)
        echoContent red "\n ---> 输入编号无效，请重新输入 [0-9]"
        menu
        ;;
    esac
}

cronFunction
menu
