const admin = require("firebase-admin");

admin.initializeApp({
  credential: admin.credential.applicationDefault(),
});

const db = admin.firestore();

const uid = "PUT_YOUR_UID_HERE";

db.collection("employees").doc(uid).set({
  role: "admin",
  createdAt: new Date()
}).then(() => {
  console.log("Admin created successfully");
  process.exit();
});
