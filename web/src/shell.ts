// From page load to play: the title over the city, character select, then the
// game. `?autostart=mode:hero` skips straight in (tests and bots).
import type * as pc from 'playcanvas';
import { Game } from './game';
import { MISSIONS } from './story/missions';
import { showTitle } from './ui/title';
import { renderPortraits, selectable, showSelect, SLICE_ROSTER } from './ui/select';

export async function runShell(app: pc.Application, canvas: HTMLCanvasElement, params: URLSearchParams): Promise<void> {
  const game = new Game(app, canvas, { test: params.has('test'), post: !params.has('nopost') });
  if (params.has('test')) (window as unknown as { __game: unknown }).__game = game;
  const auto = params.get('autostart');
  if (auto) {
    const [mode, hero] = auto.split(':');
    game.start(mode === 'story' ? 'story' : 'sandbox', hero || 'green_arrow');
    return;
  }
  game.onQuit = () => {
    const q = new URLSearchParams(location.search);
    q.delete('autostart');
    location.search = q.toString();
  };
  // Portraits render while the title is up.
  let portraits: Promise<Map<string, string>> | null = null;
  const getPortraits = () => (portraits ??= renderPortraits(app, game.world, SLICE_ROSTER).catch(() => new Map<string, string>()));
  window.setTimeout(() => void getPortraits(), 1500);
  const root = document.body;
  for (;;) {
    const choice = await showTitle(root, game.save);
    if (choice.mode === 'story') {
      const st = game.save.data.story;
      if (choice.fresh) { st.mission = 0; st.step = 0; game.save.write(); game.runner.chapter = 0; game.runner.stepIndex = 0; }
      // Story starts as the mission's hero while it has one.
      const hero = MISSIONS[game.runner.chapter]?.hero;
      if (hero) { game.start('story', hero); return; }
      const pick = await showSelect(root, game.save, 'story', await getPortraits());
      if (pick) { game.start('story', pick); return; }
    } else {
      const loading = document.createElement('div');
      loading.className = 'cc-menu';
      loading.innerHTML = '<h2>LOADING HEROES…</h2>';
      root.appendChild(loading);
      const pics = await getPortraits();
      loading.remove();
      const pick = await showSelect(root, game.save, 'sandbox', pics);
      if (pick && selectable(game.save, 'sandbox').includes(pick)) { game.start('sandbox', pick); return; }
    }
  }
}
