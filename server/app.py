import os
import re
import subprocess

from flask import Flask, jsonify, request

app = Flask(__name__)

VIDEO_ID_RE = re.compile(r'^[a-zA-Z0-9_-]{11}$')
SHARED_KEY = os.environ.get('ONDA_SHARED_KEY')

EXT_TO_MIME = {
    'm4a': 'audio/mp4',
    'webm': 'audio/webm',
    'mp3': 'audio/mpeg',
    'opus': 'audio/ogg',
    '3gp': 'audio/3gpp',
}


@app.get('/')
def health():
    return 'onda-resolver ok'


@app.get('/resolve/<video_id>')
def resolve(video_id):
    # Freno simple contra abuso automatizado de internet (no es seguridad real:
    # la app es de código abierto y cualquiera puede extraer esta clave del APK).
    if SHARED_KEY and request.headers.get('X-Onda-Key') != SHARED_KEY:
        return jsonify(error='no autorizado'), 401

    if not VIDEO_ID_RE.match(video_id):
        return jsonify(error='id de video inválido'), 400

    try:
        result = subprocess.run(
            [
                'yt-dlp', '-f', 'bestaudio',
                '--print', '%(url)s|||%(ext)s',
                '--no-playlist', '-v',
                f'https://www.youtube.com/watch?v={video_id}',
            ],
            capture_output=True, text=True, timeout=25,
        )
    except subprocess.TimeoutExpired:
        return jsonify(error='tiempo de espera agotado resolviendo el video'), 504

    if result.returncode != 0 or '|||' not in result.stdout:
        detalle = (result.stderr or result.stdout or 'no se pudo resolver el video').strip()
        return jsonify(error=detalle[-1800:], stdout_tail=result.stdout[-500:]), 502

    url, ext = result.stdout.strip().split('|||', 1)
    mime = EXT_TO_MIME.get(ext, f'audio/{ext}')
    return jsonify(url=url, mime=mime, ext=ext)


if __name__ == '__main__':
    app.run(host='0.0.0.0', port=int(os.environ.get('PORT', 10000)))
