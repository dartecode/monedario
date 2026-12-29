import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, deleteDoc, getDoc, serverTimestamp, Timestamp, setLogLevel, writeBatch } from 'firebase/firestore';

setLogLevel('silent');

let environment;
let admin;
let viewer;
const path = 'households/shared/creditCards';

function identity(uid, email, provider = 'google.com') {
  return environment.authenticatedContext(uid, {
    email,
    email_verified: true,
    firebase: { sign_in_provider: provider },
  }).firestore();
}

function card(overrides = {}) {
  return {
    name: 'Visa del hogar', closingDay: 31, dueDay: 5, currency: 'USD',
    debtCents: 0, pendingInstallments: 0, archived: false,
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...overrides,
  };
}

before(async () => {
  environment = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || 'demo-monedario',
    firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
  admin = identity('admin', 'darteto@gmail.com');
  viewer = identity('viewer', 'feergomeez28@gmail.com');
});

beforeEach(async () => {
  await environment.clearFirestore();
  await environment.withSecurityRulesDisabled(async (context) => {
    const store = context.firestore();
    await setDoc(doc(store, 'users/admin'), { email: 'darteto@gmail.com', role: 'admin', active: true });
    await setDoc(doc(store, 'users/viewer'), { email: 'feergomeez28@gmail.com', role: 'viewer', active: true });
  });
});

after(async () => {
  if (environment) {
    await environment.clearFirestore();
    await environment.cleanup();
  }
});

test('administrator creates/edits and viewer can read but cannot create, edit or archive', async () => {
  await assertSucceeds(setDoc(doc(admin, `${path}/visa`), card()));
  await assertSucceeds(getDoc(doc(viewer, `${path}/visa`)));
  await assertSucceeds(updateDoc(doc(admin, `${path}/visa`), { name: 'Visa familiar', closingDay: 28, dueDay: 10, updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(viewer, `${path}/other`), card()));
  await assertFails(updateDoc(doc(viewer, `${path}/visa`), { name: 'Cambio', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(viewer, `${path}/visa`), { archived: true, updatedAt: serverTimestamp() }));
});

test('anonymous, unknown identity, wrong provider and a role/email mismatch cannot read or write', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  const stores = [
    environment.unauthenticatedContext().firestore(),
    identity('unknown', 'someone@example.com'),
    identity('admin', 'darteto@gmail.com', 'password'),
    identity('viewer', 'darteto@gmail.com'),
  ];
  for (const store of stores) {
    await assertFails(getDoc(doc(store, `${path}/visa`)));
    await assertFails(setDoc(doc(store, `${path}/other`), card()));
  }
});

test('store credits have no closing day and cannot change type', async () => {
  const ref = doc(admin, `${path}/store`);
  await assertSucceeds(setDoc(ref, card({ name: 'Almacén', closingDay: null })));
  await assertSucceeds(updateDoc(ref, { dueDay: 31, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { closingDay: 10, updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(viewer, `${path}/other`), card({ closingDay: null })));
});

test('days, names, metadata, currency, zero opening debt and the document shape are enforced', async () => {
  const invalid = [
    { closingDay: 0 }, { closingDay: 32 }, { dueDay: 0 }, { dueDay: 32 }, { dueDay: 5.5 },
    { name: '   ' }, { name: 'x'.repeat(61) }, { currency: 'EUR' },
    { debtCents: 1 }, { pendingInstallments: 1 }, { archived: true },
    { createdAt: Timestamp.fromMillis(0) }, { updatedAt: Timestamp.fromMillis(0) }, { unexpected: true },
  ];
  for (const [index, overrides] of invalid.entries()) {
    await assertFails(setDoc(doc(admin, `${path}/invalid-${index}`), card(overrides)));
  }
});

test('configuration cannot forge debt, pending counts or creation timestamps', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  for (const changes of [{ debtCents: 100 }, { pendingInstallments: 1 }, { createdAt: Timestamp.fromMillis(0) }]) {
    await assertFails(updateDoc(doc(admin, `${path}/visa`), { ...changes, updatedAt: serverTimestamp() }));
  }
  const saved = await getDoc(doc(admin, `${path}/visa`));
  assert.equal(saved.data().debtCents, 0);
  assert.equal(saved.data().pendingInstallments, 0);
});

test('archive checks existing debt and pending installments independently; balances cannot be cleared to bypass it', async () => {
  for (const [id, debtCents, pendingInstallments] of [['debt', 1001, 0], ['installments', 0, 2]]) {
    await environment.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), `${path}/${id}`), card({ debtCents, pendingInstallments }));
    });
    await assertFails(updateDoc(doc(admin, `${path}/${id}`), { archived: true, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(admin, `${path}/${id}`), { archived: true, debtCents: 0, pendingInstallments: 0, updatedAt: serverTimestamp() }));
  }
});

test('archived history cannot be edited, reactivated or deleted', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  await assertSucceeds(updateDoc(doc(admin, `${path}/visa`), { archived: true, updatedAt: serverTimestamp() }));
  await assertSucceeds(getDoc(doc(viewer, `${path}/visa`)));
  await assertFails(updateDoc(doc(admin, `${path}/visa`), { name: 'Otro nombre', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(admin, `${path}/visa`), { archived: false, updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(doc(admin, `${path}/visa`)));
});

const purchasesPath = 'households/shared/cardPurchases';
function purchase(overrides = {}) {
  return {
    cardId: 'visa', description: 'Refrigeradora', category: 'housing',
    date: Timestamp.fromDate(new Date('2026-11-15T00:00:00Z')),
    firstMonth: Timestamp.fromDate(new Date('2026-12-01T00:00:00Z')),
    totalCents: 10000, installments: 3, previouslyPaid: 1,
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...overrides,
  };
}

function purchaseBatch(store, id, data = purchase(), cardChanges = {}, { purchaseOnly = false, cardOnly = false } = {}) {
  const batch = writeBatch(store);
  if (!cardOnly) batch.set(doc(store, `${purchasesPath}/${id}`), data);
  if (!purchaseOnly) batch.update(doc(store, `${path}/${data.cardId}`), {
    debtCents: 6666, pendingInstallments: 2,
    lastPurchaseId: id, updatedAt: serverTimestamp(), ...cardChanges,
  });
  return batch.commit();
}

test('purchases update only pending debt atomically; historical installments preserve exact cents', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  await assertSucceeds(purchaseBatch(admin, 'historical'));
  const saved = (await getDoc(doc(viewer, `${path}/visa`))).data();
  assert.equal(saved.debtCents, 6666);
  assert.equal(saved.pendingInstallments, 2);
  await assertSucceeds(getDoc(doc(viewer, `${purchasesPath}/historical`)));
  await assertFails(updateDoc(doc(admin, `${path}/visa`), { archived: true, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(admin, `${path}/visa`), { name: 'Nueva Visa', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(admin, `${purchasesPath}/historical`), { previouslyPaid: 2, updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(doc(admin, `${purchasesPath}/historical`)));
  await assertFails(purchaseBatch(admin, 'historical', purchase(), { debtCents: 13332, pendingInstallments: 4 }));
  await assertFails(purchaseBatch(admin, 'missing', purchase(), { debtCents: 13332, pendingInstallments: 4 }, { cardOnly: true }));
});

test('purchase writes reject missing counterparts, bad totals, unauthorized callers and archived cards', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  await assertFails(purchaseBatch(admin, 'isolated', purchase(), {}, { purchaseOnly: true }));
  await assertFails(purchaseBatch(admin, 'wrong-debt', purchase(), { debtCents: 6667 }));
  await assertFails(purchaseBatch(admin, 'wrong-count', purchase(), { pendingInstallments: 3 }));
  await assertFails(purchaseBatch(admin, 'mixed', purchase(), { name: 'Forged name' }));
  for (const store of [viewer, environment.unauthenticatedContext().firestore(), identity('unknown', 'someone@example.com')]) {
    await assertFails(purchaseBatch(store, 'unauthorized'));
  }
  await assertFails(purchaseBatch(admin, 'missing-card', purchase({ cardId: 'missing' })));
  await updateDoc(doc(admin, `${path}/visa`), { archived: true, updatedAt: serverTimestamp() });
  await assertFails(purchaseBatch(admin, 'archived'));
});

test('purchase schema, active expense category, dates and financial bounds are enforced', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  const invalid = [
    { totalCents: 0 }, { totalCents: -1 }, { totalCents: 1.5 }, { totalCents: 1000000000000 },
    { installments: 0 }, { installments: 121 }, { installments: 1.5 },
    { totalCents: 2, installments: 3 }, { previouslyPaid: -1 }, { previouslyPaid: 4 },
    { description: '' }, { description: '   ' }, { description: 'x'.repeat(201) },
    { category: 'salary' }, { category: 'missing' }, { unexpected: 1 },
    { firstMonth: Timestamp.fromDate(new Date('2026-12-02T00:00:00Z')) },
    { firstMonth: Timestamp.fromDate(new Date('2026-10-01T00:00:00Z')) },
    { firstMonth: Timestamp.fromDate(new Date('2100-12-01T00:00:00Z')) },
    { date: Timestamp.fromDate(new Date('1899-12-31T00:00:00Z')) },
    { createdAt: Timestamp.fromMillis(0) },
  ];
  for (const [index, changes] of invalid.entries()) {
    await assertFails(purchaseBatch(admin, `invalid-purchase-${index}`, purchase(changes)));
  }
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'households/shared/catalogs/housing'), {
      kind: 'category', type: 'expense', active: false,
    });
  });
  await assertFails(purchaseBatch(admin, 'inactive-category'));
  // A valid custom category is accepted and a fully paid historical purchase adds no debt.
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'households/shared/catalogs/pets'), {
      kind: 'category', type: 'expense', active: true,
    });
  });
  await assertSucceeds(purchaseBatch(admin, 'fully-paid', purchase({ category: 'pets', previouslyPaid: 3 }), {
    debtCents: 0, pendingInstallments: 0,
  }));
  await assertSucceeds(updateDoc(doc(admin, `${path}/visa`), { archived: true, updatedAt: serverTimestamp() }));
});

test('new purchases accumulate and cannot overflow or credit another card', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  await setDoc(doc(admin, `${path}/other`), card());
  await assertSucceeds(purchaseBatch(admin, 'first'));
  await assertSucceeds(purchaseBatch(admin, 'second', purchase({ previouslyPaid: 0 }), {
    debtCents: 16666, pendingInstallments: 5,
  }));
  const batch = writeBatch(admin);
  batch.set(doc(admin, `${purchasesPath}/wrong-card`), purchase());
  batch.update(doc(admin, `${path}/other`), {
    debtCents: 6666, pendingInstallments: 2, lastPurchaseId: 'wrong-card', updatedAt: serverTimestamp(),
  });
  await assertFails(batch.commit());
  await environment.withSecurityRulesDisabled(async (context) => {
    await updateDoc(doc(context.firestore(), `${path}/visa`), { debtCents: 999999999999 });
  });
  await assertFails(purchaseBatch(admin, 'overflow', purchase(), { debtCents: 1000000006665, pendingInstallments: 7 }));
});

function correctPurchase(store, id, changes, cardChanges, { remove = false, purchaseOnly = false, cardOnly = false, cardId = 'visa' } = {}) {
  const batch = writeBatch(store);
  if (!cardOnly) {
    const reference = doc(store, `${purchasesPath}/${id}`);
    if (remove) batch.delete(reference);
    else batch.update(reference, { ...changes, updatedAt: serverTimestamp() });
  }
  if (!purchaseOnly) batch.update(doc(store, `${path}/${cardId}`), {
    ...cardChanges, lastPurchaseId: id, updatedAt: serverTimestamp(),
  });
  return batch.commit();
}

test('purchase corrections recalculate exact outstanding amounts and deletion reverses only that purchase', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  await purchaseBatch(admin, 'editable');
  await purchaseBatch(admin, 'other-purchase', purchase(), { debtCents: 13332, pendingInstallments: 4 });
  const original = (await getDoc(doc(admin, `${purchasesPath}/editable`))).data();
  await assertSucceeds(correctPurchase(admin, 'editable', {
    description: 'Corregida', totalCents: 90001, installments: 6, previouslyPaid: 2,
    firstMonth: Timestamp.fromDate(new Date('2027-01-01T00:00:00Z')), category: 'leisure',
  }, { debtCents: 66666, pendingInstallments: 6 }));
  // 90001 / 6 = [15001, 15000, ...], two paid leaves exactly 60000.
  assert.equal((await getDoc(doc(viewer, `${path}/visa`))).data().debtCents, 66666);
  assert.ok((await getDoc(doc(admin, `${purchasesPath}/editable`))).data().createdAt.isEqual(original.createdAt));
  await assertSucceeds(correctPurchase(admin, 'editable', { totalCents: 30000, installments: 3, previouslyPaid: 1 }, {
    debtCents: 26666, pendingInstallments: 4,
  }));
  await assertSucceeds(correctPurchase(admin, 'editable', {}, { debtCents: 6666, pendingInstallments: 2 }, { remove: true }));
  assert.equal((await getDoc(doc(viewer, `${purchasesPath}/editable`))).exists(), false);
  assert.equal((await getDoc(doc(viewer, `${purchasesPath}/other-purchase`))).exists(), true);
  await assertSucceeds(correctPurchase(admin, 'other-purchase', {}, { debtCents: 0, pendingInstallments: 0 }, { remove: true }));
  await assertSucceeds(updateDoc(doc(admin, `${path}/visa`), { archived: true, updatedAt: serverTimestamp() }));
});

test('purchase corrections and deletions reject isolated, unauthorized, stale and mismatched financial changes', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  await setDoc(doc(admin, `${path}/other`), card());
  await purchaseBatch(admin, 'protected');
  const changes = { totalCents: 20000 };
  const balance = { debtCents: 13333, pendingInstallments: 2 };
  await assertFails(correctPurchase(admin, 'protected', changes, balance, { purchaseOnly: true }));
  await assertFails(correctPurchase(admin, 'protected', changes, balance, { cardOnly: true }));
  await assertFails(correctPurchase(admin, 'protected', changes, { debtCents: 13334, pendingInstallments: 2 }));
  await assertFails(correctPurchase(admin, 'protected', changes, { ...balance, pendingInstallments: 3 }));
  await assertFails(correctPurchase(admin, 'protected', { ...changes, createdAt: Timestamp.fromMillis(0) }, balance));
  await assertFails(correctPurchase(admin, 'protected', { ...changes, cardId: 'other' }, balance));
  await assertFails(correctPurchase(admin, 'protected', changes, balance, { cardId: 'other' }));
  await assertFails(correctPurchase(admin, 'protected', {}, {}, { remove: true, purchaseOnly: true }));
  await assertFails(correctPurchase(admin, 'protected', {}, { debtCents: 1, pendingInstallments: 0 }, { remove: true }));
  await assertFails(correctPurchase(admin, 'protected', {}, { debtCents: 0, pendingInstallments: 1 }, { remove: true }));
  for (const store of [viewer, environment.unauthenticatedContext().firestore(), identity('unknown', 'someone@example.com')]) {
    await assertFails(correctPurchase(store, 'protected', changes, balance));
    await assertFails(correctPurchase(store, 'protected', {}, { debtCents: 0, pendingInstallments: 0 }, { remove: true }));
  }
  await assertSucceeds(correctPurchase(admin, 'protected', changes, balance));
  // An unchanged purchase cannot be used to replay a financial increment.
  await assertFails(correctPurchase(admin, 'protected', changes, { debtCents: 20000, pendingInstallments: 4 }));
  assert.equal((await getDoc(doc(admin, `${path}/visa`))).data().debtCents, 13333);
});

test('edits retain inactive original categories but reject inactive replacements and archived history changes', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  await purchaseBatch(admin, 'inactive-original');
  await environment.withSecurityRulesDisabled(async (context) => {
    for (const category of ['housing', 'leisure']) {
      await setDoc(doc(context.firestore(), `households/shared/catalogs/${category}`), {
        kind: 'category', type: 'expense', active: false,
      });
    }
  });
  await assertSucceeds(correctPurchase(admin, 'inactive-original', { description: 'Texto corregido' }, {
    debtCents: 6666, pendingInstallments: 2,
  }));
  await assertFails(correctPurchase(admin, 'inactive-original', { category: 'leisure' }, {
    debtCents: 6666, pendingInstallments: 2,
  }));
  await assertSucceeds(correctPurchase(admin, 'inactive-original', { previouslyPaid: 3 }, {
    debtCents: 0, pendingInstallments: 0,
  }));
  await updateDoc(doc(admin, `${path}/visa`), { archived: true, updatedAt: serverTimestamp() });
  await assertFails(correctPurchase(admin, 'inactive-original', { description: 'No permitido' }, {
    debtCents: 0, pendingInstallments: 0,
  }));
  await assertFails(correctPurchase(admin, 'inactive-original', {}, { debtCents: 0, pendingInstallments: 0 }, { remove: true }));
});

test('only the backend can write payments or paid-installment markers; paid purchases stay protected', async () => {
  await setDoc(doc(admin, `${path}/visa`), card());
  await purchaseBatch(admin, 'paid-purchase');
  for (const store of [admin, viewer]) {
    await assertFails(setDoc(doc(store, 'households/shared/cardPayments/forged'), { totalCents: 6666, status: 'confirmed' }));
    await assertFails(updateDoc(doc(store, `${purchasesPath}/paid-purchase`), { paidInstallments: { 2: 'forged' }, updatedAt: serverTimestamp() }));
  }
  await environment.withSecurityRulesDisabled(async (context) => {
    await updateDoc(doc(context.firestore(), `${purchasesPath}/paid-purchase`), { paidInstallments: { 2: 'server-payment' } });
    await setDoc(doc(context.firestore(), 'households/shared/cardPayments/server-payment'), { totalCents: 3333, status: 'confirmed' });
  });
  await assertSucceeds(getDoc(doc(viewer, 'households/shared/cardPayments/server-payment')));
  await assertFails(correctPurchase(admin, 'paid-purchase', { description: 'Changed after payment' }, { debtCents: 6666, pendingInstallments: 2 }));
  await assertFails(correctPurchase(admin, 'paid-purchase', { paidInstallments: {} }, { debtCents: 6666, pendingInstallments: 2 }));
  await assertFails(correctPurchase(admin, 'paid-purchase', {}, { debtCents: 0, pendingInstallments: 0 }, { remove: true }));
  await assertFails(deleteDoc(doc(admin, 'households/shared/cardPayments/server-payment')));
  await assertFails(updateDoc(doc(admin, 'households/shared/cardPayments/server-payment'), { status: 'cancelled' }));
});

test('store credit accepts a monthly installment and debits the bank atomically', async () => {
  const credit = doc(admin, `${path}/store`);
  const bankPath = 'households/shared/accounts/bank';
  await setDoc(credit, card({ name: 'Casa Centro', closingDay: null }));
  await purchaseBatch(admin, 'fridge', purchase({ cardId: 'store' }));
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), bankPath), {
      name: 'Ahorros', initialBalanceCents: 10000, balanceCents: 10000, currency: 'USD',
      archived: false, createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    });
  });
  const batch = writeBatch(admin);
  const update = { lastPaymentId: 'monthly', updatedAt: serverTimestamp() };
  batch.set(doc(admin, 'households/shared/cardPayments/monthly'), {
    accountId: 'bank', cardId: 'store', date: Timestamp.fromDate(new Date('2027-01-05T00:00:00Z')),
    period: '2027-01', totalCents: 3333, status: 'confirmed', fingerprint: 'monthly',
    items: { fridge: { number: 2, amountCents: 3333, category: 'housing', description: 'Refrigeradora' } },
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  });
  batch.update(doc(admin, `${purchasesPath}/fridge`), { ...update, paidInstallments: { 2: 'monthly' } });
  batch.update(doc(admin, bankPath), { ...update, balanceCents: 6667, balanceOperation: 'cardPayment:monthly' });
  batch.update(credit, { ...update, debtCents: 3333, pendingInstallments: 1 });
  await assertSucceeds(batch.commit());
  assert.equal((await getDoc(credit)).data().debtCents, 3333);
  assert.equal((await getDoc(doc(admin, bankPath))).data().balanceCents, 6667);
});

test('recurring bills require an admin, active series and atomic debit', async () => {
  const series = 'households/shared/recurringExpenses/water';
  const ref = doc(admin, series);
  const data = {name:'Agua', category:'housing', frequency:'monthly', amountCents:null,
    firstDue:Timestamp.fromDate(new Date('2026-02-01')), status:'active', updatedAt:serverTimestamp()};
  await assertFails(setDoc(doc(viewer, series), data));
  await assertFails(setDoc(ref, {...data, amountCents:0}));
  await assertFails(setDoc(ref, {...data, category:'salary'}));
  await assertSucceeds(setDoc(ref,data));
  await assertSucceeds(getDoc(doc(viewer,series)));
  await assertFails(updateDoc(ref,{frequency:'daily',updatedAt:serverTimestamp()}));
  const account = doc(admin,'households/shared/accounts/bank');
  await assertSucceeds(setDoc(account,{name:'Banco',bankId:'produbanco',currency:'USD',initialBalanceCents:5000,
    balanceCents:5000,archived:false,createdAt:serverTimestamp(),updatedAt:serverTimestamp()}));
  const pay = (date,balanceCents) => {
    const id = 'rec_water_' + date;
    const batch = writeBatch(admin);
    batch.set(doc(admin,'households/shared/movements/' + id), {
      type:'expense', accountId:'bank', category:'housing', amountCents:1000, description:'Agua',
      date:Timestamp.now(), createdAt:serverTimestamp(), updatedAt:serverTimestamp()});
    batch.update(account,{balanceCents,lastMovementId:id,balanceOperation:'movement:' + id,updatedAt:serverTimestamp()});
    return batch.commit();
  };
  await assertFails(pay('20260201',5000));
  await assertSucceeds(pay('20260201',4000));
  await assertFails(pay('20260201',3000));
  await assertSucceeds(updateDoc(ref,{status:'paused',updatedAt:serverTimestamp()}));
  await assertFails(pay('20260301',3000));
  await assertSucceeds(updateDoc(ref,{status:'ended',updatedAt:serverTimestamp()}));
  await assertFails(updateDoc(ref,{status:'active',updatedAt:serverTimestamp()}));
});
