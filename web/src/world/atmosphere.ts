// The slice's fixed weather: hour 16.5 under a storm. A low sun through cloud
// with soft cascaded shadows, a cloudy sky dome, height-less exp2 fog, rain
// that follows the camera, lightning flashes, bloom and ACES tone mapping.
import * as pc from 'playcanvas';
import { rainStreak, stormSky } from './textures';

export interface Atmosphere {
  sun: pc.Entity;
  frame: pc.CameraFrame | null;
  update(dt: number, camPos: pc.Vec3): void;
  lightning(): void;
  /** 0 day .. 1 night, for window lights (16.5 in a storm reads as dusk). */
  night: number;
}

const FOG = '#5f6a76';

export function setupAtmosphere(app: pc.Application, camera: pc.Entity, opts: { post?: boolean } = {}): Atmosphere {
  const scene = app.scene;
  scene.ambientLight = new pc.Color(0.36, 0.39, 0.44);
  scene.fog.type = pc.FOG_EXP2;
  scene.fog.color = new pc.Color().fromString(FOG);
  scene.fog.density = 0.0021;
  scene.exposure = 1.15;

  const sun = new pc.Entity('sun');
  sun.addComponent('light', {
    type: 'directional', color: new pc.Color(0.86, 0.88, 0.95), intensity: 1.15,
    castShadows: true, shadowDistance: 250, numCascades: 2, cascadeDistribution: 0.6, shadowResolution: 2048,
    shadowBias: 0.25, normalOffsetBias: 0.06, shadowType: pc.SHADOW_PCF3_32F,
  });
  sun.setEulerAngles(48, 35, 0);
  app.root.addChild(sun);

  // A cool fill from the opposite side keeps shadowed faces from going black.
  const fill = new pc.Entity('fill');
  fill.addComponent('light', { type: 'directional', color: new pc.Color(0.42, 0.48, 0.58), intensity: 0.35, castShadows: false });
  fill.setEulerAngles(60, -150, 0);
  app.root.addChild(fill);

  const flash = new pc.Entity('lightning');
  flash.addComponent('light', { type: 'directional', color: new pc.Color(0.8, 0.85, 1), intensity: 0, castShadows: false });
  flash.setEulerAngles(70, 120, 0);
  app.root.addChild(flash);

  // Sky dome: an inside-out sphere carrying the storm gradient, unlit, unfogged.
  const skyTex = new pc.Texture(app.graphicsDevice, { width: 512, height: 256, format: pc.PIXELFORMAT_SRGBA8, mipmaps: true, addressU: pc.ADDRESS_REPEAT, addressV: pc.ADDRESS_CLAMP_TO_EDGE });
  skyTex.setSource(stormSky(4));
  const skyMat = new pc.StandardMaterial();
  skyMat.useLighting = false;
  skyMat.useFog = false;
  skyMat.useSkybox = false;
  skyMat.diffuse = new pc.Color(0, 0, 0);
  skyMat.emissiveMap = skyTex;
  skyMat.emissive = new pc.Color(1, 1, 1);
  skyMat.emissiveIntensity = 1;
  skyMat.cull = pc.CULLFACE_FRONT;
  skyMat.depthWrite = false;
  skyMat.update();
  const sky = new pc.Entity('sky');
  sky.addComponent('render', { type: 'sphere', material: skyMat, castShadows: false, receiveShadows: false });
  sky.setLocalScale(3000, 3000, 3000);
  app.root.addChild(sky);
  camera.camera!.clearColor = new pc.Color().fromString(FOG);
  camera.camera!.farClip = 4000;
  camera.camera!.nearClip = 0.1;

  // Rain: streaks in a box around the camera.
  const rainTex = new pc.Texture(app.graphicsDevice, { width: 8, height: 64 });
  rainTex.setSource(rainStreak());
  const rain = new pc.Entity('rain');
  rain.addComponent('particlesystem', {
    numParticles: 2500, lifetime: 0.9, rate: 0.0003, rate2: 0.0004, loop: true, autoPlay: true, preWarm: true,
    emitterShape: pc.EMITTERSHAPE_BOX, emitterExtents: new pc.Vec3(60, 1, 60), localSpace: false,
    velocityGraph: new pc.CurveSet([[0, 2], [0, -32], [0, 1]]),
    scaleGraph: new pc.Curve([0, 0.022]),
    alphaGraph: new pc.Curve([0, 0.22, 0.5, 0.26, 1, 0]),
    colorMap: rainTex, alignToMotion: true, stretch: 0.25, blendType: pc.BLEND_ADDITIVEALPHA, depthWrite: false,
    lighting: false,
  });
  app.root.addChild(rain);

  let frame: pc.CameraFrame | null = null;
  if (opts.post !== false) {
    try {
      frame = new pc.CameraFrame(app, camera.camera!);
      frame.rendering.toneMapping = pc.TONEMAP_ACES;
      frame.rendering.samples = 1;
      frame.bloom.intensity = 0.012;
      frame.bloom.blurLevel = 12;
      frame.update();
    } catch {
      frame = null;
      camera.camera!.toneMapping = pc.TONEMAP_ACES;
    }
  } else {
    camera.camera!.toneMapping = pc.TONEMAP_ACES;
  }

  let nextStrike = 8 + Math.random() * 12;
  let strikeT = -1;
  const atm: Atmosphere = {
    sun, frame, night: 0.55,
    update(dt: number, camPos: pc.Vec3) {
      sky.setPosition(camPos.x, 0, camPos.z);
      rain.setPosition(camPos.x, camPos.y + 18, camPos.z);
      rain.enabled = camPos.y < 160; // streaks read as beams from high above; the fog carries the storm there
      nextStrike -= dt;
      if (nextStrike <= 0) atm.lightning();
      if (strikeT >= 0) {
        strikeT += dt;
        // Two quick pulses.
        const k = strikeT < 0.08 ? 1 : strikeT < 0.16 ? 0.2 : strikeT < 0.24 ? 0.8 : Math.max(0, 1 - (strikeT - 0.24) * 5);
        flash.light!.intensity = 3.5 * k;
        skyMat.emissiveIntensity = 1 + 2.5 * k;
        skyMat.update();
        if (strikeT > 0.5) { strikeT = -1; flash.light!.intensity = 0; skyMat.emissiveIntensity = 1; skyMat.update(); }
      }
    },
    lightning() {
      strikeT = 0;
      nextStrike = 8 + Math.random() * 12;
    },
  };
  return atm;
}
