#!/bin/bash
# ==============================================================================
# Script: sync_plasmalogin.sh
# Descrição: Ativa o Num Lock na tela de login do Plasma Login Manager
#            (plasmalogin), usado no Fedora KDE Plasma 6 (Wayland).
# Uso: sudo bash scripts/sync_plasmalogin.sh [--language en|pt_PT|pt_BR|es]
# ==============================================================================

set -e

source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/numlock_i18n.sh"
numlock_init_language "$@"

RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${BOLD}${BLUE}$(numlock_message plm_title)${NC}\n"

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo -e "${YELLOW}$(numlock_message admin_required)${NC}"
    echo -e "$(numlock_message sudo_retry)\n"
    exec sudo bash "$(readlink -f "${BASH_SOURCE[0]}")" --language "$NUMLOCK_LANGUAGE"
fi

# Descobre o usuário da sessão gráfica, tanto via sudo quanto via pkexec
TARGET_USER="${SUDO_USER:-}"
if [ -z "$TARGET_USER" ] || [ "$TARGET_USER" = "root" ]; then
    if [ -n "${PKEXEC_UID:-}" ]; then
        TARGET_USER="$(getent passwd "$PKEXEC_UID" | cut -d: -f1 || true)"
    fi
fi

# 1. Configuração do KWin do usuário do greeter (plasmalogin)
echo -e "${BLUE}$(numlock_message plm_greeter_update)${NC}"
if id plasmalogin >/dev/null 2>&1; then
    GREETER_HOME="$(getent passwd plasmalogin | cut -d: -f6)"
    GREETER_HOME="${GREETER_HOME:-/var/lib/plasmalogin}"
    install -d -m 0755 -o plasmalogin -g plasmalogin "$GREETER_HOME/.config"
    install -d -m 0755 -o plasmalogin -g plasmalogin "$GREETER_HOME/.config/kdedefaults"
    for f in "$GREETER_HOME/.config/kcminputrc" \
             "$GREETER_HOME/.config/kdedefaults/kcminputrc"; do
        cat > "$f" <<'EOF'
[Keyboard]
NumLock=0
EOF
        chown plasmalogin:plasmalogin "$f"
        chmod 0644 "$f"
        echo -e "${GREEN}$(numlock_message file_prefix)$f$(numlock_message file_configured)${NC}"
    done
else
    echo -e "${YELLOW}$(numlock_message plm_greeter_missing)${NC}"
fi
echo

# 2. Sessão do usuário: garante NumLock=0 (0 = ligar) no kcminputrc
echo -e "${BLUE}$(numlock_message plm_user_config)${NC}"
if [ -n "$TARGET_USER" ] && [ "$TARGET_USER" != "root" ] && id "$TARGET_USER" >/dev/null 2>&1; then
    USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
    if [ -d "$USER_HOME/.config" ]; then
        sudo -u "$TARGET_USER" kwriteconfig6 --file "$USER_HOME/.config/kcminputrc" \
            --group Keyboard --key NumLock 0 || true
        echo -e "${GREEN}$(numlock_message plm_user_config_done)${NC}"
    fi
fi
echo

# 3. Regra udev para /dev/uinput (permite injetar a tecla Num Lock via software)
UINPUT_RULE_FILE="/etc/udev/rules.d/99-uinput.rules"
echo -e "${BLUE}$(numlock_message uinput_setup)${NC}"
cat > "$UINPUT_RULE_FILE" <<'EOF'
# Permite ao usuário ativo da sessão gráfica e aplicativos locais acessar /dev/uinput
KERNEL=="uinput", SUBSYSTEM=="misc", MODE="0666", TAG+="uaccess", GROUP="input"
EOF
chmod 644 "$UINPUT_RULE_FILE"
echo -e "${GREEN}$(numlock_message rule_prefix)$UINPUT_RULE_FILE$(numlock_message rule_configured)${NC}\n"

# 4. Regra udev para LEDs de teclado
LEDS_RULE_FILE="/etc/udev/rules.d/99-numlock-leds.rules"
echo -e "${BLUE}$(numlock_message leds_setup)${NC}"
cat > "$LEDS_RULE_FILE" <<'EOF'
ACTION=="add", SUBSYSTEM=="leds", KERNEL=="*::numlock", ATTR{brightness}="1", GROUP="input", MODE="0664"
EOF
chmod 644 "$LEDS_RULE_FILE"

# Recarregar udev e aplicar
udevadm control --reload-rules 2>/dev/null || true
udevadm trigger --subsystem-match=misc --sysname-match=uinput 2>/dev/null || true
chmod 666 /dev/uinput 2>/dev/null || true

# Adicionar o usuário da sessão ao grupo input, se necessário
if [ -n "$TARGET_USER" ] && [ "$TARGET_USER" != "root" ] && id "$TARGET_USER" >/dev/null 2>&1; then
    if ! id -nG "$TARGET_USER" | grep -qw input; then
        usermod -aG input "$TARGET_USER" 2>/dev/null || true
    fi
fi

echo -e "\n${BOLD}${GREEN}======================================================${NC}"
echo -e "${BOLD}${GREEN}$(numlock_message system_done)${NC}"
echo -e "${BOLD}${GREEN}$(numlock_message plm_enabled)${NC}"
echo -e "${BOLD}${GREEN}$(numlock_message uinput_enabled)${NC}"
echo -e "${BOLD}${GREEN}======================================================${NC}\n"
