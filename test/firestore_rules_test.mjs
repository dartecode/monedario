// Run through firebase emulators:exec; never targets production.
import assert from 'node:assert/strict';
import { before, test } from 'node:test';

const host = process.env.FIRESTORE_EMULATOR_HOST;
assert.ok(host, 'Run this test with the Firestore emulator.');
const project = 'demo-monedario';
const base = `http://${host}/v1/projects/${project}/databases/(default)/documents`;

function token(uid, email, verified = true) {
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  return `${encode({ alg: 'none', typ: 'JWT' })}.${encode({
    sub: uid, user_id: uid, aud: project,
    iss: `https://securetoken.google.com/${project}`,
    iat: now, exp: now + 3600, email, email_verified: verified,
    firebase: { sign_in_provider: 'google.com' },
  })}.`;
}

const admin = token('admin-uid', 'darteto@gmail.com');
const viewer = token('viewer-uid', 'feergomeez28@gmail.com');
const stranger = token('stranger-uid', 'stranger@gmail.com');

async function request(path, auth, method = 'GET', fields) {
  return fetch(`${base}/${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(auth ? { Authorization: `Bearer ${auth}` } : {}),
    },
    ...(fields ? { body: JSON.stringify({ fields }) } : {}),
  });
}

function profile(email, role, active = true) {
  return {
    email: { stringValue: email },
    role: { stringValue: role },
    active: { booleanValue: active },
  };
}

before(async () => {
  for (const [uid, email, role] of [
    ['admin-uid', 'darteto@gmail.com', 'admin'],
    ['viewer-uid', 'feergomeez28@gmail.com', 'viewer'],
    ['escalated-uid', 'feergomeez28@gmail.com', 'admin'],
    ['inactive-uid', 'darteto@gmail.com', 'admin'],
  ]) {
    const result = await request(`users/${uid}`, 'owner', 'PATCH',
      profile(email, role, uid !== 'inactive-uid'));
    assert.equal(result.status, 200, await result.text());
  }
  const result = await request('households/shared/accounts/example', 'owner', 'PATCH', {
    name: { stringValue: 'Cuenta de prueba' },
  });
  assert.equal(result.status, 200, await result.text());
});

test('both authorized members can read shared data and their own profile', async () => {
  for (const [auth, uid] of [[admin, 'admin-uid'], [viewer, 'viewer-uid']]) {
    assert.equal((await request(`users/${uid}`, auth)).status, 200);
    assert.equal((await request('households/shared/accounts/example', auth)).status, 200);
  }
});

test('missing own profile can be checked without granting financial access', async () => {
  const pending = token('pending-uid', 'darteto@gmail.com');
  assert.equal((await request('users/pending-uid', pending)).status, 404);
  assert.equal((await request('households/shared/accounts/example', pending)).status, 403);
});

test('rejects anonymous, unknown, unverified, inactive and escalated identities', async () => {
  for (const auth of [
    null, stranger,
    token('admin-uid', 'darteto@gmail.com', false),
    token('inactive-uid', 'darteto@gmail.com'),
    token('escalated-uid', 'feergomeez28@gmail.com'),
  ]) {
    assert.equal((await request('households/shared/accounts/example', auth)).status, 403);
  }
});

test('neither member can modify roles, list profiles, or read the other profile', async () => {
  for (const [auth, uid, other] of [
    [admin, 'admin-uid', 'viewer-uid'], [viewer, 'viewer-uid', 'admin-uid'],
  ]) {
    assert.equal((await request(`users/${other}`, auth)).status, 403);
    assert.equal((await request('users', auth)).status, 403);
    assert.equal((await request(`users/${uid}`, auth, 'PATCH',
      profile('darteto@gmail.com', 'admin'))).status, 403);
    assert.equal((await request(`users/${uid}`, auth, 'DELETE')).status, 403);
  }
});

test('unvalidated financial writes remain disabled', async () => {
  for (const auth of [admin, viewer]) {
    assert.equal((await request('households/shared/accounts/example', auth, 'PATCH', {
      name: { stringValue: 'Cambio no permitido' },
    })).status, 403);
  }
});

function accountFields(overrides = {}) {
  return {
    name: { stringValue: 'Banco compartido' },
    bankId: { stringValue: 'banco_pichincha' },
    currency: { stringValue: 'USD' },
    initialBalanceCents: { integerValue: '50025' },
    balanceCents: { integerValue: '50025' },
    archived: { booleanValue: false },
    ...overrides,
  };
}

async function saveAccount(id, auth, fields, create = false) {
  return fetch(`${base}:commit`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${auth}` },
    body: JSON.stringify({ writes: [{
      update: { name: `projects/${project}/databases/(default)/documents/households/shared/accounts/${id}`, fields },
      ...(create ? { currentDocument: { exists: false } } : {
        currentDocument: { exists: true }, updateMask: { fieldPaths: Object.keys(fields) },
      }),
      updateTransforms: (create ? ['createdAt', 'updatedAt'] : ['updatedAt'])
        .map((fieldPath) => ({ fieldPath, setToServerValue: 'REQUEST_TIME' })),
    }] }),
  });
}

test('admin creates and renames accounts; balances cannot be edited or deleted', async () => {
  let result = await saveAccount('bank', admin, accountFields(), true);
  assert.equal(result.status, 200, await result.text());
  assert.equal((await request('households/shared/accounts/bank', viewer)).status, 200);
  result = await saveAccount('bank', admin, { name: { stringValue: 'Nuevo nombre' } });
  assert.equal(result.status, 200, await result.text());
  for (const fields of [
    { balanceCents: { integerValue: '0' } },
    { initialBalanceCents: { integerValue: '0' } },
    { archived: { booleanValue: true } },
    { currency: { stringValue: 'EUR' } },
    { bankId: { stringValue: 'banco_guayaquil' } },
    { extra: { stringValue: 'not allowed' } },
  ]) {
    assert.equal((await saveAccount('bank', admin, fields)).status, 403);
  }
  assert.equal((await request('households/shared/accounts/bank', admin, 'DELETE')).status, 403);
});

test('only zero-balance accounts may be archived and archived accounts are immutable', async () => {
  let result = await saveAccount('zero', admin, accountFields({
    initialBalanceCents: { integerValue: '0' }, balanceCents: { integerValue: '0' },
  }), true);
  assert.equal(result.status, 200, await result.text());
  result = await saveAccount('zero', admin, { archived: { booleanValue: true } });
  assert.equal(result.status, 200, await result.text());
  for (const fields of [
    { archived: { booleanValue: false } },
    { name: { stringValue: 'Cambio' } },
  ]) {
    assert.equal((await saveAccount('zero', admin, fields)).status, 403);
  }
  assert.equal((await request('households/shared/accounts/zero', viewer)).status, 200);
});

test('rejects malformed accounts and financial writes by non-admin identities', async () => {
  for (const [index, overrides] of [
    { name: { stringValue: '' } },
    { name: { stringValue: '   ' } },
    { name: { stringValue: 'x'.repeat(61) } },
    { currency: { stringValue: 'EUR' } },
    { balanceCents: { integerValue: '1' } },
    { balanceCents: { doubleValue: 500.25 } },
    { initialBalanceCents: { integerValue: '1000000000000' }, balanceCents: { integerValue: '1000000000000' } },
    { archived: { booleanValue: true } },
    { unexpected: { booleanValue: true } },
    { bankId: { stringValue: 'banco_desconocido' } },
    { bankId: { nullValue: null } },
  ].entries()) {
    assert.equal((await saveAccount(`invalid-${index}`, admin, accountFields(overrides), true)).status, 403);
  }
  for (const [index, auth] of [viewer, stranger,
    token('pending-uid', 'darteto@gmail.com'),
    token('inactive-uid', 'darteto@gmail.com'),
    token('escalated-uid', 'feergomeez28@gmail.com'),
  ].entries()) {
    assert.equal((await saveAccount(`forbidden-${index}`, auth, accountFields(), true)).status, 403);
    assert.equal((await saveAccount('example', auth, { name: { stringValue: 'Cambio' } })).status, 403);
  }
});

test('bank is required for new accounts; legacy accounts can be assigned once', async () => {
  const fields = accountFields();
  delete fields.bankId;
  assert.equal((await saveAccount('missing-bank', admin, fields, true)).status, 403);
  let result = await saveAccount('legacy-bank', 'owner', fields, true);
  assert.equal(result.status, 200, await result.text());
  // Existing accounts remain editable before a bank is assigned.
  result = await saveAccount('legacy-bank', admin, { name: { stringValue: 'Cuenta anterior' } });
  assert.equal(result.status, 200, await result.text());
  assert.equal((await saveAccount('legacy-bank', viewer, {
    bankId: { stringValue: 'banco_guayaquil' },
  })).status, 403);
  result = await saveAccount('legacy-bank', admin, { bankId: { stringValue: 'banco_guayaquil' } });
  assert.equal(result.status, 200, await result.text());
  assert.equal((await saveAccount('legacy-bank', admin, {
    bankId: { stringValue: 'banco_pichincha' },
  })).status, 403);
});

const documentName = (path) => `projects/${project}/databases/(default)/documents/households/shared/${path}`;
const movementFields = (accountId, amount, type = 'income', overrides = {}) => ({
  accountId: { stringValue: accountId },
  type: { stringValue: type },
  amountCents: { integerValue: String(amount) },
  category: { stringValue: type === 'income' ? 'salary' : 'groceries' },
  description: { stringValue: 'Prueba de movimiento' },
  date: { timestampValue: '2026-11-10T05:00:00Z' },
  ...overrides,
});

function movementWrite(id, fields, create = true) {
  return {
    update: { name: documentName(`movements/${id}`), fields },
    currentDocument: { exists: !create },
    ...(!create ? { updateMask: { fieldPaths: Object.keys(fields) } } : {}),
    updateTransforms: (create ? ['createdAt', 'updatedAt'] : ['updatedAt'])
      .map((fieldPath) => ({ fieldPath, setToServerValue: 'REQUEST_TIME' })),
  };
}

function balanceWrite(accountId, balance, movementId) {
  return {
    update: { name: documentName(`accounts/${accountId}`), fields: {
      balanceCents: { integerValue: String(balance) }, lastMovementId: { stringValue: movementId },
      balanceOperation: { stringValue: `movement:${movementId}` },
    } },
    updateMask: { fieldPaths: ['balanceCents', 'lastMovementId', 'balanceOperation'] },
    currentDocument: { exists: true },
    updateTransforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }],
  };
}

async function commit(auth, writes) {
  return fetch(`${base}:commit`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${auth}` },
    body: JSON.stringify({ writes }),
  });
}

async function seedBank(id, cents, overrides = {}) {
  const result = await saveAccount(id, 'owner', accountFields({
    initialBalanceCents: { integerValue: String(cents) },
    balanceCents: { integerValue: String(cents) }, ...overrides,
  }), true);
  assert.equal(result.status, 200, await result.text());
}

async function assertCommit(writes, status = 200, auth = admin) {
  const result = await commit(auth, writes);
  assert.equal(result.status, status, await result.text());
}

test('income, expense, edit, change of type/account and delete keep all balances coherent', async () => {
  await seedBank('ledger-a', 50000);
  await seedBank('ledger-b', 20000);
  await assertCommit([
    movementWrite('income', movementFields('ledger-a', 10000)),
    balanceWrite('ledger-a', 60000, 'income'),
  ]);
  await assertCommit([
    movementWrite('expense', movementFields('ledger-a', 4000, 'expense')),
    balanceWrite('ledger-a', 56000, 'expense'),
  ]);
  await assertCommit([
    movementWrite('income', movementFields('ledger-a', 15000), false),
    balanceWrite('ledger-a', 61000, 'income'),
  ]);
  await assertCommit([
    movementWrite('income', movementFields('ledger-a', 2000, 'expense'), false),
    balanceWrite('ledger-a', 44000, 'income'),
  ]);
  // Editing a movement to another account reverses the original account.
  await assertCommit([
    movementWrite('income', movementFields('ledger-b', 2000, 'expense'), false),
    balanceWrite('ledger-a', 46000, 'income'),
    balanceWrite('ledger-b', 18000, 'income'),
  ]);
  await assertCommit([
    { delete: documentName('movements/income') },
    balanceWrite('ledger-b', 20000, 'income'),
  ]);
  await assertCommit([
    { delete: documentName('movements/expense') },
    balanceWrite('ledger-a', 50000, 'expense'),
  ]);
  for (const [id, expected] of [['ledger-a', '50000'], ['ledger-b', '20000']]) {
    const result = await request(`households/shared/accounts/${id}`, viewer);
    assert.equal(result.status, 200);
    assert.equal((await result.json()).fields.balanceCents.integerValue, expected);
  }
});

test('rejects standalone, incorrect, repeated and unauthorized financial writes', async () => {
  await seedBank('secure-ledger', 50000);
  const fields = movementFields('secure-ledger', 10000);
  await assertCommit([movementWrite('secure-income', fields)], 403);
  await assertCommit([balanceWrite('secure-ledger', 60000, 'secure-income')], 403);
  await assertCommit([
    movementWrite('secure-income', fields), balanceWrite('secure-ledger', 60001, 'secure-income'),
  ], 403);
  for (const auth of [viewer, stranger, token('inactive-uid', 'darteto@gmail.com')]) {
    await assertCommit([
      movementWrite('secure-income', fields), balanceWrite('secure-ledger', 60000, 'secure-income'),
    ], 403, auth);
  }
  await assertCommit([
    movementWrite('secure-income', fields), balanceWrite('secure-ledger', 60000, 'secure-income'),
  ]);
  assert.equal((await request('households/shared/movements/secure-income', viewer)).status, 200);
  assert.equal((await request('households/shared/movements/secure-income', stranger)).status, 403);
  // Reapplying the same amount a second time is not a valid update delta.
  await assertCommit([
    movementWrite('secure-income', fields, false), balanceWrite('secure-ledger', 70000, 'secure-income'),
  ], 403);
  await assertCommit([{ delete: documentName('movements/secure-income') }], 403);
  await assertCommit([movementWrite('secure-income', { description: { stringValue: 'Sin banco actualizado' } }, false)], 403);
  await assertCommit([balanceWrite('secure-ledger', 70000, 'secure-income')], 403);
});

test('rejects invalid data, missing/archived accounts and partial account changes', async () => {
  await seedBank('validation-ledger', 50000);
  await seedBank('archived-ledger', 0, { archived: { booleanValue: true } });
  for (const [index, overrides] of [
    { amountCents: { integerValue: '0' } },
    { amountCents: { integerValue: '-100' } },
    { amountCents: { doubleValue: 100.25 } },
    { type: { stringValue: 'transfer' } },
    { category: { stringValue: 'groceries' } },
    { category: { stringValue: 'unknown' } },
    { description: { stringValue: 'x'.repeat(201) } },
    { date: { stringValue: '2026-11-10' } },
    { unexpected: { booleanValue: true } },
  ].entries()) {
    await assertCommit([
      movementWrite(`invalid-movement-${index}`, movementFields('validation-ledger', 10000, 'income', overrides)),
      balanceWrite('validation-ledger', 60000, `invalid-movement-${index}`),
    ], 403);
  }
  await assertCommit([
    movementWrite('archived-income', movementFields('archived-ledger', 10000)),
    balanceWrite('archived-ledger', 10000, 'archived-income'),
  ], 403);
  await assertCommit([movementWrite('missing-account', movementFields('absent-ledger', 10000))], 403);
  await seedBank('destination-ledger', 20000);
  await assertCommit([
    movementWrite('account-switch', movementFields('validation-ledger', 10000)),
    balanceWrite('validation-ledger', 60000, 'account-switch'),
  ]);
  await assertCommit([
    movementWrite('account-switch', movementFields('destination-ledger', 10000), false),
    balanceWrite('destination-ledger', 30000, 'account-switch'),
  ], 403);
  // A rejected batch must leave both the movement and balances untouched.
  const result = await request('households/shared/movements/account-switch', admin);
  assert.equal((await result.json()).fields.accountId.stringValue, 'validation-ledger');
});

function catalogWrite(id, fields, create = true) {
  return {
    update: { name: documentName(`catalogs/${id}`), fields },
    currentDocument: { exists: !create },
    ...(!create ? { updateMask: { fieldPaths: Object.keys(fields) } } : {}),
    updateTransforms: (create ? ['createdAt', 'updatedAt'] : ['updatedAt'])
      .map((fieldPath) => ({ fieldPath, setToServerValue: 'REQUEST_TIME' })),
  };
}

const bankCatalog = () => ({
  kind: { stringValue: 'bank' }, name: { stringValue: 'Banco nuevo' }, active: { booleanValue: true },
});
const categoryCatalog = () => ({
  kind: { stringValue: 'category' }, name: { stringValue: 'Mascotas' }, active: { booleanValue: true },
  type: { stringValue: 'expense' }, emoji: { stringValue: '🐾' },
});

test('dynamic catalogs support new records and deactivation preserves existing references', async () => {
  await assertCommit([
    catalogWrite('custom-bank', bankCatalog()), catalogWrite('pets', categoryCatalog()),
  ]);
  assert.equal((await request('households/shared/catalogs/pets', viewer)).status, 200);
  let result = await saveAccount('custom-account', admin, accountFields({ bankId: { stringValue: 'custom-bank' } }), true);
  assert.equal(result.status, 200, await result.text());
  await assertCommit([
    movementWrite('pets-expense', movementFields('custom-account', 1025, 'expense', { category: { stringValue: 'pets' } })),
    balanceWrite('custom-account', 49000, 'pets-expense'),
  ]);
  await assertCommit([
    catalogWrite('pets', { active: { booleanValue: false } }, false),
    catalogWrite('custom-bank', { active: { booleanValue: false } }, false),
  ]);
  result = await saveAccount('inactive-bank-account', admin, accountFields({ bankId: { stringValue: 'custom-bank' } }), true);
  assert.equal(result.status, 403);
  await assertCommit([
    movementWrite('inactive-pets', movementFields('custom-account', 1000, 'expense', { category: { stringValue: 'pets' } })),
    balanceWrite('custom-account', 48000, 'inactive-pets'),
  ], 403);
  // Existing movements may keep their now inactive category when corrected.
  await assertCommit([
    movementWrite('pets-expense', { amountCents: { integerValue: '2025' } }, false),
    balanceWrite('custom-account', 48000, 'pets-expense'),
  ]);
  // Deactivating a bank does not freeze its existing bank accounts.
  await assertCommit([
    movementWrite('custom-bank-income', movementFields('custom-account', 1000)),
    balanceWrite('custom-account', 49000, 'custom-bank-income'),
  ]);
  assert.equal((await request('households/shared/movements/pets-expense', viewer)).status, 200);
  await assertCommit([catalogWrite('pets', { active: { booleanValue: true }, emoji: { stringValue: '🐶' } }, false)]);
  await assertCommit([
    movementWrite('reactivated-pets', movementFields('custom-account', 1000, 'expense', { category: { stringValue: 'pets' } })),
    balanceWrite('custom-account', 48000, 'reactivated-pets'),
  ]);
});

test('only admin manages catalogs; schemas, category types and references are protected', async () => {
  for (const [index, auth] of [viewer, stranger, token('inactive-uid', 'darteto@gmail.com')].entries()) {
    await assertCommit([catalogWrite(`forbidden-bank-${index}`, bankCatalog())], 403, auth);
    await assertCommit([catalogWrite(`forbidden-category-${index}`, categoryCatalog())], 403, auth);
  }
  await assertCommit([catalogWrite('protected-category', categoryCatalog())]);
  await assertCommit([catalogWrite('protected-category', { type: { stringValue: 'income' } }, false)], 403);
  await assertCommit([catalogWrite('protected-category', { kind: { stringValue: 'bank' } }, false)], 403);
  await assertCommit([{ delete: documentName('catalogs/protected-category') }], 403);
  for (const [index, overrides] of [
    { name: { stringValue: '   ' } }, { emoji: { stringValue: '' } },
    { type: { stringValue: 'transfer' } }, { active: { stringValue: 'true' } },
    { emoji: { stringValue: 'x'.repeat(33) } },
  ].entries()) {
    await assertCommit([catalogWrite(`bad-category-${index}`, { ...categoryCatalog(), ...overrides })], 403);
  }
  await assertCommit([catalogWrite('salary', categoryCatalog())], 403);
  await assertCommit([catalogWrite('banco_pichincha', categoryCatalog())], 403);
  await assertCommit([catalogWrite('groceries', bankCatalog())], 403);
  await assertCommit([catalogWrite('bank-with-extra-field', { ...bankCatalog(), logo: { stringValue: 'untrusted' } })], 403);
  // A category cannot be used as a bank, nor a bank as a category.
  let result = await saveAccount('category-as-bank', admin, accountFields({ bankId: { stringValue: 'protected-category' } }), true);
  assert.equal(result.status, 403);
});

test('initial catalog bootstrap accepts all built-in entries in one atomic write', async () => {
  const banks = ['banco_pichincha', 'banco_guayaquil', 'banco_del_pacifico', 'produbanco',
    'banco_del_austro', 'banco_bolivariano', 'banco_internacional', 'banco_solidario'];
  const categories = ['salary', 'otherIncome', 'groceries', 'housing', 'transport', 'health', 'leisure', 'atm', 'otherExpense'];
  await assertCommit([
    ...banks.map((id) => catalogWrite(id, bankCatalog())),
    ...categories.map((id) => catalogWrite(id, {
      ...categoryCatalog(), type: { stringValue: ['salary', 'otherIncome'].includes(id) ? 'income' : 'expense' },
    })),
  ]);
});

function transferFields(sourceId, destinationId, cents, overrides = {}) {
  return {
    sourceId: { stringValue: sourceId }, destinationId: { stringValue: destinationId },
    amountCents: { integerValue: String(cents) }, date: { timestampValue: '2026-11-10T05:00:00Z' },
    description: { stringValue: 'Transferencia de prueba' }, ...overrides,
  };
}

function transferWrite(id, fields, create = true) {
  return {
    update: { name: documentName(`transfers/${id}`), fields }, currentDocument: { exists: !create },
    ...(!create ? { updateMask: { fieldPaths: Object.keys(fields) } } : {}),
    updateTransforms: (create ? ['createdAt', 'updatedAt'] : ['updatedAt'])
      .map((fieldPath) => ({ fieldPath, setToServerValue: 'REQUEST_TIME' })),
  };
}

function transferBalanceWrite(accountId, balance, transferId) {
  return {
    update: { name: documentName(`accounts/${accountId}`), fields: {
      balanceCents: { integerValue: String(balance) }, lastTransferId: { stringValue: transferId },
      balanceOperation: { stringValue: `transfer:${transferId}` },
    } }, updateMask: { fieldPaths: ['balanceCents', 'lastTransferId', 'balanceOperation'] },
    currentDocument: { exists: true },
    updateTransforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }],
  };
}

test('transfers create, correct amounts, reverse direction, change both accounts and delete atomically', async () => {
  for (const [id, cents] of [['transfer-a', 50000], ['transfer-b', 20000], ['transfer-c', 10000], ['transfer-d', 7000]]) {
    await seedBank(id, cents);
  }
  await assertCommit([
    transferWrite('full-transfer', transferFields('transfer-a', 'transfer-b', 5000)),
    transferBalanceWrite('transfer-a', 45000, 'full-transfer'), transferBalanceWrite('transfer-b', 25000, 'full-transfer'),
  ]);
  assert.equal((await request('households/shared/transfers/full-transfer', viewer)).status, 200);
  assert.equal((await request('households/shared/transfers/full-transfer', stranger)).status, 403);
  await assertCommit([
    transferWrite('full-transfer', transferFields('transfer-a', 'transfer-b', 7501), false),
    transferBalanceWrite('transfer-a', 42499, 'full-transfer'), transferBalanceWrite('transfer-b', 27501, 'full-transfer'),
  ]);
  await assertCommit([
    transferWrite('full-transfer', transferFields('transfer-b', 'transfer-a', 2000), false),
    transferBalanceWrite('transfer-a', 52000, 'full-transfer'), transferBalanceWrite('transfer-b', 18000, 'full-transfer'),
  ]);
  // Four affected accounts must fit the Firestore per-write and batch read limits.
  await assertCommit([
    transferWrite('full-transfer', transferFields('transfer-c', 'transfer-d', 3000), false),
    transferBalanceWrite('transfer-a', 50000, 'full-transfer'), transferBalanceWrite('transfer-b', 20000, 'full-transfer'),
    transferBalanceWrite('transfer-c', 7000, 'full-transfer'), transferBalanceWrite('transfer-d', 10000, 'full-transfer'),
  ]);
  await assertCommit([
    { delete: documentName('transfers/full-transfer') },
    transferBalanceWrite('transfer-c', 10000, 'full-transfer'), transferBalanceWrite('transfer-d', 7000, 'full-transfer'),
  ]);
  let total = 0;
  for (const [id, expected] of [['transfer-a', 50000], ['transfer-b', 20000], ['transfer-c', 10000], ['transfer-d', 7000]]) {
    const response = await request(`households/shared/accounts/${id}`, viewer);
    const balance = Number((await response.json()).fields.balanceCents.integerValue);
    assert.equal(balance, expected);
    total += balance;
  }
  assert.equal(total, 87000);
  // A transfer does not create income or expense records.
  assert.equal((await request('households/shared/movements/full-transfer', admin)).status, 404);
});

test('rejects partial, incorrect, replayed and unauthorized transfer operations', async () => {
  await seedBank('safe-source', 50000);
  await seedBank('safe-destination', 20000);
  const transfer = transferWrite('safe-transfer', transferFields('safe-source', 'safe-destination', 5000));
  const debit = transferBalanceWrite('safe-source', 45000, 'safe-transfer');
  const credit = transferBalanceWrite('safe-destination', 25000, 'safe-transfer');
  await assertCommit([transfer], 403);
  await assertCommit([debit, credit], 403);
  await assertCommit([transfer, debit], 403);
  await assertCommit([transfer, credit], 403);
  await assertCommit([transfer, debit, transferBalanceWrite('safe-destination', 25001, 'safe-transfer')], 403);
  for (const auth of [viewer, stranger, token('inactive-uid', 'darteto@gmail.com'), token('pending-transfer-uid', 'darteto@gmail.com')]) {
    await assertCommit([transfer, debit, credit], 403, auth);
  }
  await assertCommit([transfer, debit, credit]);
  const unchanged = transferWrite('safe-transfer', transferFields('safe-source', 'safe-destination', 5000), false);
  await assertCommit([unchanged, transferBalanceWrite('safe-source', 40000, 'safe-transfer'),
    transferBalanceWrite('safe-destination', 30000, 'safe-transfer')], 403);
  await assertCommit([{ delete: documentName('transfers/safe-transfer') }], 403);
  await assertCommit([transferWrite('safe-transfer', { description: { stringValue: 'Actualización aislada' } }, false)], 403);
  await assertCommit([unchanged, debit, credit], 403, viewer);
  await assertCommit([{ delete: documentName('transfers/safe-transfer') },
    transferBalanceWrite('safe-source', 50000, 'safe-transfer'), transferBalanceWrite('safe-destination', 20000, 'safe-transfer')], 403, viewer);
  // Rejected operations leave the original state intact.
  const result = await request('households/shared/accounts/safe-source', admin);
  assert.equal((await result.json()).fields.balanceCents.integerValue, '45000');
});

test('transfer schema, distinct accounts, archival and balance bounds are enforced', async () => {
  await seedBank('valid-transfer-source', 50000);
  await seedBank('valid-transfer-destination', 20000);
  await seedBank('archived-transfer-destination', 0, { archived: { booleanValue: true } });
  for (const [index, overrides] of [
    { amountCents: { integerValue: '0' } }, { amountCents: { integerValue: '-1' } },
    { amountCents: { doubleValue: 50.25 } }, { amountCents: { integerValue: '1000000000000' } },
    { destinationId: { stringValue: 'valid-transfer-source' } },
    { description: { stringValue: 'x'.repeat(201) } }, { date: { stringValue: '2026-11-10' } },
    { category: { stringValue: 'salary' } },
  ].entries()) {
    const id = `invalid-transfer-${index}`;
    await assertCommit([
      transferWrite(id, transferFields('valid-transfer-source', 'valid-transfer-destination', 5000, overrides)),
      transferBalanceWrite('valid-transfer-source', 45000, id), transferBalanceWrite('valid-transfer-destination', 25000, id),
    ], 403);
  }
  await assertCommit([
    transferWrite('archived-transfer', transferFields('valid-transfer-source', 'archived-transfer-destination', 5000)),
    transferBalanceWrite('valid-transfer-source', 45000, 'archived-transfer'),
    transferBalanceWrite('archived-transfer-destination', 5000, 'archived-transfer'),
  ], 403);
  await assertCommit([transferWrite('missing-transfer-account', transferFields('valid-transfer-source', 'absent-transfer-account', 5000)),
    transferBalanceWrite('valid-transfer-source', 45000, 'missing-transfer-account')], 403);
  await seedBank('overflow-transfer-account', 999999999999);
  await assertCommit([
    transferWrite('overflow-transfer', transferFields('valid-transfer-source', 'overflow-transfer-account', 1)),
    transferBalanceWrite('valid-transfer-source', 49999, 'overflow-transfer'),
    transferBalanceWrite('overflow-transfer-account', 1000000000000, 'overflow-transfer'),
  ], 403);
});

test('a balance update cannot simultaneously satisfy a movement and transfer', async () => {
  await seedBank('mixed-a', 50000);
  await seedBank('mixed-b', 20000);
  await assertCommit([
    movementWrite('mixed-income', movementFields('mixed-a', 10000)),
    balanceWrite('mixed-a', 60000, 'mixed-income'),
  ]);
  await assertCommit([
    transferWrite('mixed-transfer', transferFields('mixed-b', 'mixed-a', 5000)),
    transferBalanceWrite('mixed-a', 65000, 'mixed-transfer'), transferBalanceWrite('mixed-b', 15000, 'mixed-transfer'),
  ]);
  for (const marker of ['movement', 'transfer']) {
    await assertCommit([
      movementWrite('mixed-income', movementFields('mixed-a', 20000), false),
      transferWrite('mixed-transfer', transferFields('mixed-b', 'mixed-a', 15000), false),
      marker === 'movement' ? balanceWrite('mixed-a', 75000, 'mixed-income') : transferBalanceWrite('mixed-a', 75000, 'mixed-transfer'),
      transferBalanceWrite('mixed-b', 5000, 'mixed-transfer'),
    ], 403);
  }
  // Legitimate sequential operations retain both pointers and apply both deltas.
  await assertCommit([
    movementWrite('mixed-income', movementFields('mixed-a', 20000), false),
    balanceWrite('mixed-a', 75000, 'mixed-income'),
  ]);
  await assertCommit([
    transferWrite('mixed-transfer', transferFields('mixed-b', 'mixed-a', 15000), false),
    transferBalanceWrite('mixed-a', 85000, 'mixed-transfer'), transferBalanceWrite('mixed-b', 5000, 'mixed-transfer'),
  ]);
});
