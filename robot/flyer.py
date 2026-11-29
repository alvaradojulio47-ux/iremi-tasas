#!/usr/bin/env python3
"""IREMI · Genera el flyer de tasas y lo manda por Telegram.

Abre tu propia app en un navegador sin pantalla, entra con el usuario del asistente,
refresca los precios y le saca una foto al flyer. Sale idéntico al que ves tú, porque
es el mismo: no hay una segunda copia del diseño que se pueda desactualizar.

Uso:
    python3 ~/iremi-mcp/flyer.py            manda el flyer por Telegram
    python3 ~/iremi-mcp/flyer.py --ver      solo lo guarda en /tmp/flyer.png, no lo manda
    python3 ~/iremi-mcp/flyer.py --chat ID  lo manda a otro chat (por ejemplo, el grupo)

Lee el correo y la contraseña del asistente de ~/.iremi_bot.env y el token del bot de
~/.hermes/.env. No necesita las llaves del robot.
"""
import os, sys, json, time, urllib.request, urllib.parse, mimetypes, uuid

APP = 'https://alvaradojulio47-ux.github.io/iremi-tasas/IREMI_Mobile.html'
SALIDA = '/tmp/flyer.png'
HOME = os.path.expanduser('~')


def leer_env(ruta):
    d = {}
    try:
        for l in open(ruta, encoding='utf-8'):
            l = l.strip()
            if '=' in l and not l.startswith('#'):
                k, v = l.split('=', 1)
                d[k.strip()] = v.strip().strip('"').strip("'")
    except FileNotFoundError:
        pass
    return d


def enviar_foto(token, chat, ruta, pie):
    """Manda la imagen por Telegram. Devuelve (True, '') o (False, motivo)."""
    borde = uuid.uuid4().hex
    tipo = mimetypes.guess_type(ruta)[0] or 'image/png'
    partes = []
    for campo, valor in (('chat_id', str(chat)), ('caption', pie)):
        partes.append(('--%s\r\nContent-Disposition: form-data; name="%s"\r\n\r\n%s\r\n'
                       % (borde, campo, valor)).encode())
    partes.append(('--%s\r\nContent-Disposition: form-data; name="photo"; filename="flyer.png"\r\n'
                   'Content-Type: %s\r\n\r\n' % (borde, tipo)).encode())
    partes.append(open(ruta, 'rb').read())
    partes.append(('\r\n--%s--\r\n' % borde).encode())
    cuerpo = b''.join(partes)
    pet = urllib.request.Request(
        'https://api.telegram.org/bot%s/sendPhoto' % token, data=cuerpo,
        headers={'Content-Type': 'multipart/form-data; boundary=' + borde})
    try:
        with urllib.request.urlopen(pet, timeout=60) as r:
            d = json.load(r)
        return (True, '') if d.get('ok') else (False, d.get('description') or 'respuesta no ok')
    except Exception as e:
        return False, str(e)[:200]


def main():
    ver = '--ver' in sys.argv
    chat = None
    if '--chat' in sys.argv:
        chat = sys.argv[sys.argv.index('--chat') + 1]

    cred = leer_env(HOME + '/.iremi_bot.env')
    correo = cred.get('IREMI_BOT_EMAIL')
    clave = cred.get('IREMI_BOT_PASSWORD')
    if not correo or not clave:
        print('✗ No encuentro el usuario del asistente en ~/.iremi_bot.env'); return 1

    henv = leer_env(HOME + '/.hermes/.env')
    token = henv.get('TELEGRAM_BOT_TOKEN')
    if chat is None:
        chat = (henv.get('TELEGRAM_ALLOWED_USERS') or '').split(',')[0].strip()
    if not ver and (not token or not chat):
        print('✗ Falta el token del bot o el chat en ~/.hermes/.env'); return 1

    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        print('✗ Falta Playwright. Instálalo con:\n'
              '    ~/iremi-mcp/venv/bin/pip install playwright\n'
              '    ~/iremi-mcp/venv/bin/playwright install chromium'); return 1

    t0 = time.time()
    with sync_playwright() as pw:
        navegador = pw.chromium.launch(args=['--no-sandbox', '--disable-dev-shm-usage', '--disable-gpu'])
        pagina = navegador.new_page(viewport={'width': 520, 'height': 1000}, device_scale_factor=2)
        pagina.set_default_timeout(60000)
        try:
            pagina.goto(APP, wait_until='domcontentloaded')

            # entrar
            pagina.fill('#lg_email', correo)
            pagina.fill('#lg_pass', clave)
            pagina.click('#lg_btn')
            try:
                pagina.wait_for_selector('#login', state='hidden', timeout=90000)
            except Exception:
                err = pagina.locator('#login_err').inner_text().strip()
                print('✗ No pude entrar a la app. %s' % (err or 'sin detalle'))
                print('  Revisa que %s esté agregado en Más → Usuarios.' % correo)
                return 1

            # pestaña Tasas y refrescar precios
            pagina.click('#nb_t')
            pagina.wait_for_timeout(500)
            pagina.evaluate('() => fetchAllRates()')
            pagina.wait_for_timeout(1500)

            flyer = pagina.locator('#flyer')
            if not flyer.count():
                print('✗ No encuentro el flyer en la página.'); return 1
            flyer.screenshot(path=SALIDA)
        finally:
            navegador.close()

    seg = time.time() - t0
    tam = os.path.getsize(SALIDA) // 1024
    print('✓ Flyer generado en %s (%s KB, %.1f s)' % (SALIDA, tam, seg))

    if ver:
        print('  (--ver: no lo mandé)')
        return 0

    pie = 'IREMI · Tasas del ' + time.strftime('%d/%m a las %H:%M')
    ok, motivo = enviar_foto(token, chat, SALIDA, pie)
    print('✓ Enviado por Telegram' if ok else '✗ No se pudo enviar: ' + motivo)
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
