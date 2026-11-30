import { initializeApp } from 'firebase/app';
import {
  initializeFirestore,
  persistentLocalCache,
  collection,
  doc
} from 'firebase/firestore';
import { getAuth } from 'firebase/auth';

const firebaseConfig = {
  apiKey: "AIzaSyCFGweYcgmcfP5zS6M1ytOfKYKUbHfsols",
  authDomain: "mec-book-shop.firebaseapp.com",
  databaseURL: "https://mec-book-shop-default-rtdb.asia-southeast1.firebasedatabase.app",
  projectId: "mec-book-shop",
  storageBucket: "mec-book-shop.firebasestorage.app",
  messagingSenderId: "721921338336",
  appId: "1:721921338336:web:bcd6215a75b163145cd985",
  measurementId: "G-M0GZ9BXGBV"
};

const app = initializeApp(firebaseConfig);

export const db = initializeFirestore(app, {
  localCache: persistentLocalCache(),
  experimentalForceLongPolling: true
});

export const auth = getAuth(app);

export function getStoreCol(storeId, collectionName) {
  const safeId = storeId && storeId.trim() ? storeId.trim() : 'default';
  return collection(db, 'stores', safeId, collectionName);
}

export function getStoreDoc(storeId, collectionName, docId) {
  return doc(getStoreCol(storeId, collectionName), docId);
}
