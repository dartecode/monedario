import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const project = JSON.parse(readFileSync('.firebaserc', 'utf8')).projects.default;
const mode = process.argv[2] ?? 'build';
if (!['run', 'build', 'deploy'].includes(mode)) {
  throw new Error('Uso: node tool/web.mjs [run|build|deploy]');
}

function run(command, args, capture = false) {
  const result = spawnSync(command, args, {
    encoding: 'utf8',
    stdio: capture ? ['ignore', 'pipe', 'inherit'] : 'inherit',
  });
  if (result.error) throw result.error;
  if (result.status !== 0) {
    if (capture) {
      console.error(result.stdout || 'Falló Firebase CLI. Revisa la conexión y la sesión de firebase login.');
    }
    process.exit(result.status ?? 1);
  }
  return result.stdout;
}

function firebase(...args) {
  const output = run('firebase', [
    ...args, '--project', project, '--non-interactive', '--json',
  ], true);
  return JSON.parse(output).result;
}

const apps = firebase('apps:list', 'WEB');
let appId = process.env.FIREBASE_WEB_APP_ID;
if (appId && !apps.some(app => app.appId === appId)) {
  throw new Error('FIREBASE_WEB_APP_ID no pertenece al proyecto ' + project);
}
if (!appId && apps.length > 1) {
  throw new Error('Hay varias apps web. Define FIREBASE_WEB_APP_ID con el ID de Monedario.');
}
if (!appId && apps.length === 0) {
  console.log('Registrando Monedario Web en ' + project);
  appId = firebase('apps:create', 'WEB', 'Monedario Web').appId;
}
appId ??= apps[0].appId;

const { sdkConfig } = firebase('apps:sdkconfig', 'WEB', appId);
const keys = ['apiKey', 'appId', 'projectId', 'messagingSenderId', 'authDomain', 'storageBucket'];
if (sdkConfig.projectId !== project || sdkConfig.appId !== appId ||
    !keys.every(key => sdkConfig[key])) {
  throw new Error('Configuración web incompleta o de otra aplicación.');
}
const target = mode === 'run' ? ['run', '-d', 'chrome'] : ['build', 'web', '--release'];
run('flutter', [...target, ...keys.map(key => `--dart-define=${key}=${sdkConfig[key]}`)]);
if (mode === 'deploy') {
  run('firebase', ['deploy', '--only', 'hosting', '--project', project]);
}
