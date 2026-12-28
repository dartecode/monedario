import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';

const file = process.argv[2];
const rules = readFileSync(file, 'utf8');
try {
  const env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || 'demo-monedario',
    firestore: { rules },
  });
  console.log('COMPILE OK:', file);
  await env.cleanup();
} catch (e) {
  console.log('COMPILE FAIL:', file);
  console.log(e.message);
  process.exitCode = 1;
}
