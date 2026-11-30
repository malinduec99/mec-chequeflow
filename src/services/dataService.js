import {
  onSnapshot,
  addDoc,
  updateDoc,
  deleteDoc,
  doc,
  setDoc,
  getDoc,
  serverTimestamp,
  increment,
  query,
  orderBy
} from 'firebase/firestore';
import { db, getStoreCol, getStoreDoc } from '../firebase';

const DEMO_STORAGE_KEY = 'mec_chequeflow_demo_v1';

export function getTodayStr() {
  const now = new Date();
  const y = now.getFullYear();
  const m = String(now.getMonth() + 1).padStart(2, '0');
  const d = String(now.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export function addDaysStr(days) {
  const d = new Date();
  d.setDate(d.getDate() + days);
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}

function getInitialDemoData() {
  const today = getTodayStr();
  return {
    bank_accounts: [
      {
        docId: 'demo_acc_1',
        bankName: 'Commercial Bank',
        branch: 'Colombo Fort',
        accountNo: '1004589201',
        holderName: 'Main Operations Account',
        accountType: 'Current',
        balance: 1450000,
        isDefault: true,
        isChequeDefault: true
      },
      {
        docId: 'demo_acc_2',
        bankName: 'Sampath Bank',
        branch: 'Kandy City',
        accountNo: '002910048821',
        holderName: 'Supplier Settlement A/C',
        accountType: 'Current',
        balance: 685000,
        isDefault: false,
        isChequeDefault: false
      }
    ],
    suppliers: [
      {
        docId: 'demo_sup_1',
        name: 'Lanka Distributors (Pvt) Ltd',
        phone: '077-4521890',
        email: 'accounts@lankadist.lk',
        address: 'Colombo 11'
      },
      {
        docId: 'demo_sup_2',
        name: 'Atlas Stationery & Paper Co.',
        phone: '011-2698541',
        email: 'billing@atlaspaper.lk',
        address: 'Peliyagoda'
      },
      {
        docId: 'demo_sup_3',
        name: 'Ceylon Tech Imports',
        phone: '071-8892341',
        email: 'finance@ceylontech.lk',
        address: 'Dehiwala'
      }
    ],
    cheques: [
      {
        docId: 'demo_chq_1',
        direction: 'Issued',
        chequeNumber: '482910',
        chequeDate: today,
        issueDate: addDaysStr(-14),
        amount: 185000,
        partyName: 'Lanka Distributors (Pvt) Ltd',
        supplierId: 'demo_sup_1',
        invoiceNo: 'INV-2026-0891',
        invoiceDate: addDaysStr(-14),
        bankAccountId: 'demo_acc_1',
        bankName: 'Commercial Bank',
        accountNo: '1004589201',
        status: 'Pending',
        crossed: true,
        notes: 'Monthly wholesale stock settlement'
      },
      {
        docId: 'demo_chq_2',
        direction: 'Issued',
        chequeNumber: '482914',
        chequeDate: addDaysStr(3),
        issueDate: addDaysStr(-7),
        amount: 94500,
        partyName: 'Atlas Stationery & Paper Co.',
        supplierId: 'demo_sup_2',
        invoiceNo: 'ATL-9942',
        invoiceDate: addDaysStr(-7),
        bankAccountId: 'demo_acc_2',
        bankName: 'Sampath Bank',
        accountNo: '002910048821',
        status: 'Pending',
        crossed: true,
        notes: 'Paper & office supplies batch'
      },
      {
        docId: 'demo_chq_3',
        direction: 'Received',
        chequeNumber: '771023',
        chequeDate: today,
        issueDate: addDaysStr(-5),
        amount: 120000,
        partyName: 'Kandy Supermart',
        supplierId: '',
        invoiceNo: 'POS-4410',
        invoiceDate: addDaysStr(-5),
        bankAccountId: 'demo_acc_1',
        bankName: 'Commercial Bank',
        accountNo: '1004589201',
        status: 'Deposited',
        crossed: true,
        notes: 'Customer wholesale credit settlement'
      },
      {
        docId: 'demo_chq_4',
        direction: 'Issued',
        chequeNumber: '482899',
        chequeDate: addDaysStr(-4),
        issueDate: addDaysStr(-20),
        amount: 62000,
        partyName: 'Ceylon Tech Imports',
        supplierId: 'demo_sup_3',
        invoiceNo: 'CTI-3302',
        invoiceDate: addDaysStr(-20),
        bankAccountId: 'demo_acc_1',
        bankName: 'Commercial Bank',
        accountNo: '1004589201',
        status: 'Cleared',
        crossed: true,
        clearedDate: addDaysStr(-4),
        notes: 'POS Thermal printers & scanners'
      }
    ],
    bank_transactions: [
      {
        docId: 'demo_tx_1',
        accountId: 'demo_acc_1',
        bankName: 'Commercial Bank',
        accountNo: '1004589201',
        type: 'Debit',
        amount: 62000,
        description: 'Cheque #482899 Cleared — Ceylon Tech Imports (CTI-3302)',
        referenceNo: '482899',
        source: 'Cheque',
        date: addDaysStr(-4),
        isReconciled: true
      },
      {
        docId: 'demo_tx_2',
        accountId: 'demo_acc_1',
        bankName: 'Commercial Bank',
        accountNo: '1004589201',
        type: 'Credit',
        amount: 450000,
        description: 'Daily POS Cash Deposit',
        referenceNo: 'DEP-1120',
        source: 'Deposit',
        date: addDaysStr(-2),
        isReconciled: true
      }
    ]
  };
}

export function loadDemoState() {
  try {
    const raw = localStorage.getItem(DEMO_STORAGE_KEY);
    if (raw) return JSON.parse(raw);
  } catch (e) {
    console.warn('Failed to parse demo state', e);
  }
  const init = getInitialDemoData();
  saveDemoState(init);
  return init;
}

export function saveDemoState(state) {
  try {
    localStorage.setItem(DEMO_STORAGE_KEY, JSON.stringify(state));
  } catch (e) {
    console.warn('Failed to save demo state', e);
  }
}

export function resetDemoState() {
  const init = getInitialDemoData();
  saveDemoState(init);
  return init;
}

export function normalizeDateStr(raw) {
  if (!raw) return '';
  if (typeof raw === 'string') {
    const cleaned = raw.trim();
    if (/^\d{4}-\d{2}-\d{2}/.test(cleaned)) return cleaned.substring(0, 10);
  }
  if (raw?.seconds) {
    return new Date(raw.seconds * 1000).toISOString().slice(0, 10);
  }
  if (typeof raw?.toDate === 'function') {
    return raw.toDate().toISOString().slice(0, 10);
  }
  const d = new Date(raw);
  if (!isNaN(d.getTime())) return d.toISOString().slice(0, 10);
  return '';
}

/**
 * Subscribe to all relevant collections for a live Firestore workspace
 * (works identically for MECPOS stores and Universal Standard accounts).
 */
export function subscribeWorkspace(storeId, callbacks) {
  const unsubs = [];

  unsubs.push(
    onSnapshot(getStoreCol(storeId, 'bank_accounts'), (snap) => {
      const list = snap.docs.map((d) => ({ ...d.data(), docId: d.id }));
      callbacks.onBankAccounts(list);
    })
  );

  unsubs.push(
    onSnapshot(getStoreCol(storeId, 'bank_transactions'), (snap) => {
      const list = snap.docs
        .map((d) => ({ ...d.data(), docId: d.id }))
        .sort((a, b) => (b.date || '').localeCompare(a.date || ''));
      callbacks.onTransactions(list);
    })
  );

  unsubs.push(
    onSnapshot(getStoreCol(storeId, 'suppliers'), (snap) => {
      const list = snap.docs.map((d) => ({ ...d.data(), docId: d.id }));
      callbacks.onSuppliers(list);
    })
  );

  unsubs.push(
    onSnapshot(getStoreCol(storeId, 'cheques'), (snap) => {
      const list = snap.docs.map((d) => ({
        ...d.data(),
        docId: d.id,
        sourceCollection: 'cheques'
      }));
      callbacks.onCheques(list);
    })
  );

  unsubs.push(
    onSnapshot(getStoreCol(storeId, 'supplierInvoices'), (snap) => {
      const list = snap.docs.map((d) => ({ ...d.data(), docId: d.id }));
      callbacks.onSupplierInvoices(list);
    })
  );

  return () => unsubs.forEach((u) => u && u());
}

export async function addBankAccount(storeId, accountData) {
  const payload = {
    bankName: accountData.bankName.trim(),
    branch: (accountData.branch || '').trim(),
    accountNo: accountData.accountNo.trim(),
    holderName: (accountData.holderName || '').trim(),
    accountType: accountData.accountType || 'Current',
    balance: parseFloat(accountData.balance) || 0,
    isDefault: !!accountData.isDefault,
    isChequeDefault: !!accountData.isChequeDefault,
    storeId,
    createdAt: serverTimestamp(),
    lastTransactionAt: serverTimestamp()
  };
  const ref = await addDoc(getStoreCol(storeId, 'bank_accounts'), payload);
  return ref.id;
}

export async function updateBankAccount(storeId, docId, updates) {
  await updateDoc(getStoreDoc(storeId, 'bank_accounts', docId), updates);
}

export async function deleteBankAccount(storeId, docId) {
  await deleteDoc(getStoreDoc(storeId, 'bank_accounts', docId));
}

export async function recordManualBankTransaction(storeId, { account, type, amount, description, referenceNo, date, staffName }) {
  const numAmount = parseFloat(amount) || 0;
  if (numAmount <= 0 || !account) throw new Error('Invalid bank transaction amount or account');

  const delta = type === 'Credit' ? numAmount : -numAmount;
  await updateDoc(getStoreDoc(storeId, 'bank_accounts', account.docId), {
    balance: increment(delta),
    lastTransactionAt: serverTimestamp()
  });

  const txDoc = {
    accountId: account.docId,
    bankName: account.bankName || 'Bank',
    accountNo: account.accountNo || '',
    holderName: account.holderName || '',
    amount: numAmount,
    type,
    description: description || `${type} Entry`,
    referenceNo: referenceNo || `TX-${Date.now().toString().slice(-6)}`,
    source: type === 'Credit' ? 'Deposit' : 'Withdrawal',
    isReconciled: true,
    date: date || getTodayStr(),
    timestamp: serverTimestamp(),
    storeId,
    staffName: staffName || 'User'
  };

  await addDoc(getStoreCol(storeId, 'bank_transactions'), txDoc);
}

export async function addSupplier(storeId, supplierData) {
  const payload = {
    name: supplierData.name.trim(),
    phone: (supplierData.phone || '').trim(),
    email: (supplierData.email || '').trim(),
    address: (supplierData.address || '').trim(),
    storeId,
    createdAt: serverTimestamp()
  };
  const ref = await addDoc(getStoreCol(storeId, 'suppliers'), payload);
  return ref.id;
}

export async function addChequeEntry(storeId, chequeData, syncToSupplierInvoices = false) {
  const payload = {
    direction: chequeData.direction || 'Issued',
    chequeNumber: chequeData.chequeNumber.trim(),
    chequeDate: chequeData.chequeDate,
    issueDate: chequeData.issueDate || getTodayStr(),
    amount: parseFloat(chequeData.amount) || 0,
    partyName: chequeData.partyName.trim(),
    supplierId: chequeData.supplierId || '',
    invoiceNo: (chequeData.invoiceNo || '').trim(),
    invoiceDate: chequeData.invoiceDate || chequeData.issueDate || getTodayStr(),
    bankAccountId: chequeData.bankAccountId || '',
    bankName: chequeData.bankName || '',
    accountNo: chequeData.accountNo || '',
    status: chequeData.status || 'Pending',
    crossed: chequeData.crossed !== false,
    notes: (chequeData.notes || '').trim(),
    storeId,
    createdAt: serverTimestamp()
  };

  let linkedSupplierInvoiceId = '';
  if (syncToSupplierInvoices && payload.direction === 'Issued') {
    const invRef = await addDoc(getStoreCol(storeId, 'supplierInvoices'), {
      supplierName: payload.partyName,
      supplierId: payload.supplierId,
      invoiceNo: payload.invoiceNo || `CHQ-${payload.chequeNumber}`,
      invoiceDate: payload.invoiceDate,
      totalAmount: payload.amount,
      grandTotal: payload.amount,
      paymentMethod: 'Cheque',
      chequeNumber: payload.chequeNumber,
      chequeDate: payload.chequeDate,
      chequeStatus: payload.status,
      bankAccountId: payload.bankAccountId,
      bankName: payload.bankName,
      status: payload.status === 'Cleared' ? 'Paid' : 'Pending',
      notes: payload.notes,
      storeId,
      createdAt: serverTimestamp()
    });
    linkedSupplierInvoiceId = invRef.id;
    payload.linkedSupplierInvoiceId = linkedSupplierInvoiceId;
  }

  const ref = await addDoc(getStoreCol(storeId, 'cheques'), payload);
  return ref.id;
}

export async function updateChequeStatusFirestore(storeId, cheque, newStatus, bankAccount, bounceReason = '', staffName = 'User') {
  const prevStatus = (cheque.status || 'Pending');
  const amount = parseFloat(cheque.amount) || 0;
  const isIssued = (cheque.direction || 'Issued') === 'Issued';

  // 1. Update Cheque document (or supplierInvoices if synced directly from MECPOS)
  if (cheque.sourceCollection === 'supplierInvoices') {
    await updateDoc(getStoreDoc(storeId, 'supplierInvoices', cheque.docId), {
      chequeStatus: newStatus,
      status: newStatus === 'Cleared' ? 'Paid' : newStatus === 'Bounced' ? 'Bounced' : 'Pending',
      bounceReason: bounceReason || '',
      clearedDate: newStatus === 'Cleared' ? getTodayStr() : ''
    });
  } else {
    await updateDoc(getStoreDoc(storeId, 'cheques', cheque.docId), {
      status: newStatus,
      bounceReason: bounceReason || '',
      clearedDate: newStatus === 'Cleared' ? getTodayStr() : '',
      updatedAt: serverTimestamp()
    });
    if (cheque.linkedSupplierInvoiceId) {
      try {
        await updateDoc(getStoreDoc(storeId, 'supplierInvoices', cheque.linkedSupplierInvoiceId), {
          chequeStatus: newStatus,
          status: newStatus === 'Cleared' ? 'Paid' : 'Pending'
        });
      } catch (e) {
        console.warn('Linked supplier invoice update skipped:', e);
      }
    }
  }

  // 2. Bank Management System Integration on Clear (or Reversal from Cleared -> Bounced)
  if (newStatus === 'Cleared' && prevStatus !== 'Cleared' && bankAccount && amount > 0) {
    const delta = isIssued ? -amount : amount;
    await updateDoc(getStoreDoc(storeId, 'bank_accounts', bankAccount.docId), {
      balance: increment(delta),
      lastTransactionAt: serverTimestamp()
    });

    await addDoc(getStoreCol(storeId, 'bank_transactions'), {
      accountId: bankAccount.docId,
      bankName: bankAccount.bankName || 'Bank',
      accountNo: bankAccount.accountNo || '',
      holderName: bankAccount.holderName || '',
      amount,
      type: isIssued ? 'Debit' : 'Credit',
      description: `Cheque #${cheque.chequeNumber} Cleared — ${cheque.partyName}${cheque.invoiceNo ? ` (${cheque.invoiceNo})` : ''}`,
      referenceNo: cheque.chequeNumber || cheque.invoiceNo || '',
      source: 'Cheque',
      isReconciled: true,
      date: getTodayStr(),
      timestamp: serverTimestamp(),
      storeId,
      staffName
    });
  } else if (prevStatus === 'Cleared' && newStatus === 'Bounced' && bankAccount && amount > 0) {
    // Reverse previous bank entry if a cleared cheque later bounced
    const reverseDelta = isIssued ? amount : -amount;
    await updateDoc(getStoreDoc(storeId, 'bank_accounts', bankAccount.docId), {
      balance: increment(reverseDelta),
      lastTransactionAt: serverTimestamp()
    });

    await addDoc(getStoreCol(storeId, 'bank_transactions'), {
      accountId: bankAccount.docId,
      bankName: bankAccount.bankName || 'Bank',
      accountNo: bankAccount.accountNo || '',
      holderName: bankAccount.holderName || '',
      amount,
      type: isIssued ? 'Credit' : 'Debit',
      description: `Cheque #${cheque.chequeNumber} Bounced Reversal — ${bounceReason || 'Returned'}`,
      referenceNo: cheque.chequeNumber || '',
      source: 'Cheque Reversal',
      isReconciled: true,
      date: getTodayStr(),
      timestamp: serverTimestamp(),
      storeId,
      staffName
    });
  }
}

export async function deleteChequeFirestore(storeId, cheque) {
  if (cheque.sourceCollection === 'supplierInvoices') {
    throw new Error('MECPOS POS Supplier Invoices cannot be deleted from ChequeFlow; mark as Cancelled instead.');
  }
  await deleteDoc(getStoreDoc(storeId, 'cheques', cheque.docId));
}

export async function getOrCreateUniversalProfile(uid, profileData) {
  const ref = doc(db, 'universal_cheque_users', uid);
  const snap = await getDoc(ref);
  if (snap.exists()) {
    return snap.data();
  }
  const workspaceId = `univ_${uid.slice(0, 12)}`;
  const newProfile = {
    uid,
    workspaceId,
    businessName: profileData.businessName || 'My Business',
    email: profileData.email || '',
    currency: profileData.currency || 'LKR',
    accountMode: 'universal',
    createdAt: serverTimestamp()
  };
  await setDoc(ref, newProfile);
  return newProfile;
}

export async function getUniversalProfile(uid) {
  const ref = doc(db, 'universal_cheque_users', uid);
  const snap = await getDoc(ref);
  return snap.exists() ? snap.data() : null;
}

export function exportChequesToCSV(cheques, currency = 'LKR') {
  const headers = [
    'Direction',
    'Cheque No',
    'Cheque Date',
    'Issue Date',
    'Supplier / Party',
    'Invoice / Bill No',
    'Bank',
    'Account No',
    `Amount (${currency})`,
    'Status',
    'Notes'
  ];
  const rows = cheques.map((c) => [
    c.direction || 'Issued',
    `"${(c.chequeNumber || '').replace(/"/g, '""')}"`,
    c.chequeDate || '',
    c.issueDate || '',
    `"${(c.partyName || '').replace(/"/g, '""')}"`,
    `"${(c.invoiceNo || '').replace(/"/g, '""')}"`,
    `"${(c.bankName || '').replace(/"/g, '""')}"`,
    `"${(c.accountNo || '').replace(/"/g, '""')}"`,
    Number(c.amount || 0).toFixed(2),
    c.status || 'Pending',
    `"${(c.notes || '').replace(/"/g, '""')}"`
  ]);
  const csv = [headers.join(','), ...rows.map((r) => r.join(','))].join('\n');
  const blob = new Blob([csv], { type: 'text/csv;charset=utf-8;' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = `cheque_register_${getTodayStr()}.csv`;
  a.click();
  URL.revokeObjectURL(url);
}
