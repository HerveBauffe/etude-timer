// Étude Timer : barre de progression de la phase en cours dans la barre du haut de GNOME.
//
// L'appli écrit $XDG_RUNTIME_DIR/etude-timer/panel.json seulement quand la phase change
// (début, pause, reprise, fin). L'extension relit le fichier quand il change et se redessine
// d'elle-même toutes les 60 s : rien ne bouge plus souvent (c'est fait pour ne pas distraire).
// Fichier : {"pid", "kind": "work"|"break", "startMs", "endMs", "frozen"}.
import GLib from 'gi://GLib';
import Gio from 'gi://Gio';
import St from 'gi://St';
import Clutter from 'gi://Clutter';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';

const WIDTH = 48;
const HEIGHT = 6;
const REDRAW_SECONDS = 60;

// Couleurs de l'appli : braise (travail), pétale (pause), gris (en pause).
const COLORS = {
    work: [1.0, 0.416, 0.29],
    break: [0.914, 0.722, 0.796],
    frozen: [0.62, 0.631, 0.702],
};

/// Le PID est-il encore celui d'Étude Timer ? Après un plantage, un autre programme peut
/// recevoir le même numéro : on vérifie l'exécutable (le lien /usr/bin/etude-timer du RPM mène
/// aussi à …/etude_timer).
function isEtudeTimer(pid) {
    try {
        return GLib.file_read_link(`/proc/${pid}/exe`).endsWith('/etude_timer');
    } catch {
        return false; // processus disparu
    }
}

export default class EtudeTimerPanelExtension extends Extension {
    enable() {
        this._dir = GLib.build_filenamev([GLib.get_user_runtime_dir(), 'etude-timer']);
        this._path = GLib.build_filenamev([this._dir, 'panel.json']);
        this._state = null;

        this._button = new PanelMenu.Button(0.5, this.metadata.name, true);
        this._button.reactive = false;
        this._area = new St.DrawingArea({
            width: WIDTH,
            height: HEIGHT,
            y_align: Clutter.ActorAlign.CENTER,
        });
        this._area.connect('repaint', area => this._repaint(area));
        this._button.add_child(this._area);
        Main.panel.addToStatusArea(this.uuid, this._button, 0, 'right');

        // Le dossier peut ne pas exister encore (appli jamais lancée) : on le crée pour le surveiller.
        GLib.mkdir_with_parents(this._dir, 0o700);
        this._monitor = Gio.File.new_for_path(this._dir).monitor_directory(Gio.FileMonitorFlags.WATCH_MOVES, null);
        this._monitor.connect('changed', () => this._reload());
        this._timeout = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, REDRAW_SECONDS, () => {
            this._reload();
            return GLib.SOURCE_CONTINUE;
        });
        this._reload();
    }

    disable() {
        if (this._timeout) GLib.source_remove(this._timeout);
        this._timeout = null;
        this._monitor?.cancel();
        this._monitor = null;
        this._button?.destroy();
        this._button = null;
        this._area = null;
        this._state = null;
    }

    _read() {
        try {
            const [, bytes] = GLib.file_get_contents(this._path);
            const s = JSON.parse(new TextDecoder().decode(bytes));
            // Appli fermée ou plantée : son processus n'existe plus, pas de barre fantôme.
            return Number.isInteger(s.pid) && isEtudeTimer(s.pid) ? s : null;
        } catch {
            return null; // pas de fichier (aucune phase en cours) ou fichier illisible
        }
    }

    _reload() {
        if (!this._button) return;
        this._state = this._read();
        this._button.visible = this._state !== null;
        this._area.queue_repaint();
    }

    _fraction(s) {
        if (typeof s.frozen === 'number') return Math.min(Math.max(s.frozen, 0), 1);
        if (typeof s.startMs !== 'number' || typeof s.endMs !== 'number' || s.endMs <= s.startMs) return 1;
        return Math.min(Math.max((Date.now() - s.startMs) / (s.endMs - s.startMs), 0), 1);
    }

    _repaint(area) {
        const s = this._state;
        const cr = area.get_context();
        const [w, h] = area.get_surface_size();
        const r = h / 2;
        const pill = width => {
            cr.newSubPath();
            cr.arc(r, r, r, Math.PI / 2, (3 * Math.PI) / 2);
            cr.arc(Math.max(width - r, r), r, r, (3 * Math.PI) / 2, Math.PI / 2);
            cr.closePath();
        };
        if (s) {
            cr.setSourceRGBA(1, 1, 1, 0.18);
            pill(w);
            cr.fill();
            const f = this._fraction(s);
            if (f > 0) {
                const [red, green, blue] = typeof s.frozen === 'number' ? COLORS.frozen : (s.kind === 'break' ? COLORS.break : COLORS.work);
                cr.setSourceRGBA(red, green, blue, 1);
                pill(Math.max(w * f, h));
                cr.fill();
            }
            // Repères à ¼, ½ et ¾.
            cr.setSourceRGBA(1, 1, 1, 0.45);
            for (const q of [0.25, 0.5, 0.75]) cr.rectangle(Math.round(w * q), 0, 1, h);
            cr.fill();
        }
        cr.$dispose();
    }
}
