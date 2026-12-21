// Story data, ported verbatim from scripts/world/missions.gd: the acts, the
// difficulty ramp, the speakers' colours, and the slice's missions (the
// prologue and Mission 01).

export type Cam = 'black' | 'title' | 'aerial' | 'sky' | 'player' | 'boss';
/** [camera, speaker, line] */
export type ShotSpec = [Cam, string, string];
/** ['player' | 'boss' | 'over' | 'two', line] */
export type LineSpec = [string, string];

export interface Step {
  do: 'scene' | 'radio' | 'rooftop' | 'goto' | 'rescue' | 'defeat';
  at?: string; label?: string; radius?: number; count?: number;
  shots?: ShotSpec[]; lines?: [string, string][];
  foes?: string[]; grounded?: boolean; boss?: boolean; escape?: boolean; mult?: number;
  intro?: LineSpec[]; outro?: LineSpec[];
}

export interface Mission {
  id: string; act: number; title: string; hero: string; weather?: string; hour?: number;
  unlock?: string[]; unlock_note?: string; next?: string; steps: Step[];
}

export const ACTS: Record<number, [string, string]> = {
  0: ['PROLOGUE', 'THE END OF EVERYTHING'],
  1: ['ACT I', 'THE CITIES FALL'],
  2: ['ACT II', 'THE BROKEN TIMELINE'],
  3: ['ACT III', 'WAR OF THE EARTHS'],
  4: ['ACT IV', "THE VILLAINS' VICTORY"],
  5: ['ACT V', 'ONE LAST TOMORROW'],
};

/** How hard story foes hit, by act (Act I eases you in). */
export const RAMP: Record<number, number> = { 0: 0.5, 1: 0.55, 2: 0.8, 3: 1, 4: 1, 5: 1 };

/** Speaker name colours in cutscenes and on the radio. */
export const VOICES: Record<string, string> = {
  'Oliver Queen': '#5aff6a',
  'Felicity Smoak': '#ffd27a',
  'The Monitor': '#9fe0ff',
  'John Diggle': '#ffb070',
  'Malcolm Merlyn': '#ff6a5a',
  'Cisco Ramon': '#ffb070',
  'Barry Allen': '#ff5a4a',
  'Caitlin Snow': '#a8e8ff',
  'Iris West-Allen': '#ffc0d0',
  'Reverse-Flash': '#ffd23a',
  'Kara Danvers': '#6a9aff',
  'Alex Danvers': '#9ab0ff',
  'J\'onn J\'onzz': '#6aff9a',
  'Reign': '#ff5a5a',
  'Lex Luthor': '#6bff6b',
  'Sara Lance': '#f0f0f0',
  'Gideon': '#ffcf6a',
  'Ray Palmer': '#6ac8ff',
  'Mick Rory': '#ff8a3a',
  'Vandal Savage': '#c8a060',
  'Savitar': '#9fd8ff',
  'Jay Garrick': '#ffd23a',
  'Damien Darhk': '#c080ff',
  'Zoom': '#4a6aff',
  'Overgirl': '#ff4a4a',
  'Clark Kent': '#4a7aff',
  'Lois Lane': '#ffd0a0',
  'Kate Kane': '#ff4a4a',
  'Alice': '#ffd0e0',
  'Jefferson Pierce': '#8fd0ff',
  'Tobias Whale': '#e8e8e8',
  'The Architect': '#ffe6a0',
  'John Constantine': '#ffcf6a',
  'Courtney Whitmore': '#ffd23a',
  'Harbinger': '#9fe0ff',
  'Narrator': '#ffffff',
};

export const MISSIONS: Mission[] = [
  {id: "prologue", act: 0, title: "The End of Everything", hero: "green_arrow", weather: "storm", hour: 16.5, steps: [
    {do: "scene", shots: [
      ["black", "Oliver Queen", "For years, I believed my mission was simple. Protect my city. Save the innocent. Stop the monsters hiding behind money, power, and corruption."],
      ["black", "Oliver Queen", "Then I learned the truth. My city was only one piece of something much bigger."],
      ["black", "Oliver Queen", "Worlds beyond our own. Timelines that should never have existed. People who were supposed to die... and people who should never have been born."],
      ["black", "Oliver Queen", "Every time we saved the world, we thought we had won."],
      ["aerial", "", ""],
      ["player", "Oliver Queen", "Felicity, tell me you're seeing this."],
      ["aerial", "Felicity Smoak", "I'm seeing about seventeen different versions of this, and somehow every single one is getting worse."],
      ["player", "Oliver Queen", "Define worse."],
      ["aerial", "Felicity Smoak", "The moon just disappeared from three parallel universes. And Oliver? Something is deleting entire timelines."],
      ["sky", "", ""],
      ["player", "Oliver Queen", "Get everyone underground. Now."],
      ["sky", "The Monitor", "Oliver Queen. Your sacrifice was not the end."],
      ["sky", "The Monitor", "It was the beginning."],
      ["title", "CRISIS CITY", "THE MULTIVERSE IS UNDER ATTACK.\nYOUR LEGACY WILL DETERMINE WHAT SURVIVES."],
    ]},
  ]},
  
  {id: "m01", act: 1, title: "A City Without Tomorrow", hero: "green_arrow", weather: "storm", hour: 16.5,
    unlock: ["spartan", "overwatch", "black_canary", "speedy", "arsenal"],
    unlock_note: "UNLOCKED: Star City open world", next: "NEW OBJECTIVE: Reach S.T.A.R. Labs.", steps: [
    {do: "rooftop", at: "Star City Downtown"},
    {do: "goto", at: "SCPD", label: "Reach the evacuation zone"},
    {do: "rescue", at: "SCPD", count: 3, label: "Rescue civilians from the collapsing buildings"},
    {do: "radio", lines: [
      ["John Diggle", "Oliver, I've got armed hostiles moving through the evacuation zone. They aren't ordinary soldiers."],
      ["Oliver Queen", "Then what are they?"],
      ["John Diggle", "They're wearing the faces of people we've already buried."]]},
    {do: "defeat", at: "Star City Downtown", foes: ["shadow_demon", "shadow_demon", "shadow_demon"], grounded: true,
      label: "Fight the shadow creatures"},
    {do: "goto", at: "Queen Consolidated", label: "Locate the source of the temporal disturbance"},
    {do: "defeat", at: "Queen Consolidated", foes: ["malcolm_merlyn"], boss: true, escape: true, mult: 2.0,
      label: "Survive the arrival of an unexpected enemy",
      intro: [["player", "No. You're dead."],
        ["boss", "You really should stop saying that, Oliver. It keeps becoming embarrassing."],
        ["player", "Malcolm."],
        ["boss", "I assure you, this reunion is just as unpleasant for me."]],
      outro: [["player", "Who brought you back?"],
        ["boss", "You still think this is about bringing people back?"],
        ["boss", "The world is being rewritten. And for once, Oliver, you aren't the man holding the pen."]]},
  ]},
];
