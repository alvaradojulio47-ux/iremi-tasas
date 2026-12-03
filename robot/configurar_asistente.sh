#!/bin/bash
# IREMI · Parte 3 (como usuario hermes): conecta la personalidad, las herramientas IREMI
# y la lista de quién puede hablarle, a un Hermes que ya tiene Telegram configurado.
#
# Antes de correr esto:
#   1. hermes setup           -> clave de Anthropic y modelo
#   2. hermes setup gateway   -> elegir Telegram y pegar el token del bot
# Después de eso, este script deja el asistente con la cara de IREMI.
#
# Se puede correr más de una vez.
set -e
[ "$(whoami)" = hermes ] || { echo "Ejecútalo como el usuario hermes:  su - hermes"; exit 1; }

M=$HOME/iremi-mcp
HB=$(command -v hermes || echo $HOME/.local/bin/hermes)
[ -x "$HB" ] || { echo "No encuentro Hermes. Primero instálalo y corre 'hermes setup'."; exit 1; }
[ -f "$M/SOUL.md" ] || { echo "No encuentro $M/SOUL.md (lo deja la parte 1)."; exit 1; }
[ -f "$M/iremi_mcp.py" ] || { echo "No encuentro $M/iremi_mcp.py (lo deja la parte 1)."; exit 1; }

mkdir -p ~/.hermes
# La personalidad y el contexto van juntos en un solo archivo: Hermes solo lee SOUL.md
cp $M/SOUL.md ~/.hermes/SOUL.md
if [ -f "$M/CONTEXTO_IREMI.md" ]; then
  printf '\n\n' >> ~/.hermes/SOUL.md
  cat $M/CONTEXTO_IREMI.md >> ~/.hermes/SOUL.md
  echo "✅ Personalidad + contexto IREMI instalados en ~/.hermes/SOUL.md"
else
  echo "✅ Personalidad IREMI instalada en ~/.hermes/SOUL.md (sin CONTEXTO_IREMI.md)"
fi

read -p "Tu número de usuario de Telegram (el que puede hablarle) [1052061514]: " TGU
TGU=${TGU:-1052061514}

$M/venv/bin/python - "$TGU" "$M" <<'PY'
import sys, os, yaml
tgu, m = sys.argv[1:3]
home = os.path.expanduser('~')

# ── 1) .env: solo tú puedes hablarle, y se quita lo de WhatsApp ────────────
envp = f'{home}/.hermes/.env'
viejas = ('WHATSAPP_ENABLED=', 'WHATSAPP_MODE=', 'WHATSAPP_ALLOWED_USERS=', 'WHATSAPP_ALLOW_ALL_USERS=',
          'TELEGRAM_ALLOWED_USERS=', 'GATEWAY_ALLOW_ALL_USERS=')
lineas = [l for l in (open(envp).read().splitlines() if os.path.exists(envp) else [])
          if not l.startswith(viejas)]
lineas += [f'TELEGRAM_ALLOWED_USERS={tgu.replace(" ", "")}', 'GATEWAY_ALLOW_ALL_USERS=false']
open(envp, 'w').write('\n'.join(lineas) + '\n')
os.chmod(envp, 0o600)

# ── 2) config.yaml: sin terminal/archivos/navegador/código, con las herramientas IREMI ──
cp = f'{home}/.hermes/config.yaml'
cfg = (yaml.safe_load(open(cp)) if os.path.exists(cp) else None) or {}
ag = cfg.setdefault('agent', {}) or {}
cfg['agent'] = ag
ag['disabled_toolsets'] = sorted(set((ag.get('disabled_toolsets') or []) +
                                     ['terminal', 'file', 'browser', 'execute_code']))
cfg.setdefault('mcp_servers', {})['iremi'] = {
    'command': f'{m}/venv/bin/python',
    'args': [f'{m}/iremi_mcp.py'],
    'env': {'IREMI_BOT_ENV': f'{home}/.iremi_bot.env'}}
yaml.safe_dump(cfg, open(cp, 'w'), allow_unicode=True, sort_keys=False)

# ── 3) avisar si Telegram todavía no está puesto ──────────────────────────
tok = any(l.startswith('TELEGRAM_BOT_TOKEN=') and len(l.split('=', 1)[1].strip()) > 10
          for l in open(envp).read().splitlines())
print('✅ Herramientas IREMI conectadas · herramientas peligrosas apagadas')
print(f'✅ Solo el usuario de Telegram {tgu} puede hablarle')
if not tok:
    print('⚠  No veo el token del bot. Corre:  hermes setup gateway   y elige Telegram.')
PY

echo "Reiniciando el asistente para que tome la personalidad y las herramientas..."
# XDG_RUNTIME_DIR: al entrar con 'su -' systemd no sabe a qué sesión hablarle
XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)} systemctl --user restart hermes-gateway 2>/dev/null \
  || $HB gateway install \
  || echo "⚠ No pude reiniciarlo. Míralo con: hermes gateway status"
sleep 3
echo
echo "✅ Listo. Escríbele por Telegram al bot, por ejemplo:  ¿cuánto gané hoy?"
echo "   Si no responde:  hermes gateway status"
