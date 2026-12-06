/// <reference path="../pb_data/types.d.ts" />

// Quittungen und Rechnungen (Foto oder PDF), ausgelesen per QR-Code oder Texterkennung

const memberRule = '@request.auth.id != "" && household.members.id ?= @request.auth.id';

migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  const households = app.findCollectionByNameOrId("households");
  const accounts = app.findCollectionByNameOrId("accounts");
  const categories = app.findCollectionByNameOrId("categories");
  const transactions = app.findCollectionByNameOrId("transactions");
  const visible = memberRule + " && (private = false || created_by = @request.auth.id)";

  app.save(new Collection({
    type: "base",
    name: "documents",
    listRule: visible,
    viewRule: visible,
    createRule: memberRule + " && created_by = @request.auth.id",
    updateRule: visible,
    deleteRule: visible,
    fields: [
      { name: "household", type: "relation", collectionId: households.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "kind", type: "select", maxSelect: 1, values: ["receipt", "invoice"] },
      { name: "status", type: "select", maxSelect: 1, values: ["open", "paid"] },
      {
        name: "file", type: "file", maxSelect: 1, maxSize: 15728640, protected: true, required: true,
        mimeTypes: ["image/jpeg", "image/png", "image/heic", "image/webp", "application/pdf"],
      },
      { name: "parsed", type: "json", maxSize: 20000 },
      { name: "amount", type: "number", onlyInt: true },
      { name: "creditor", type: "text", max: 200 },
      { name: "iban", type: "text", max: 40 },
      { name: "reference", type: "text", max: 60 },
      { name: "message", type: "text", max: 300 },
      { name: "due_date", type: "date" },
      { name: "category", type: "relation", collectionId: categories.id, maxSelect: 1 },
      { name: "account", type: "relation", collectionId: accounts.id, maxSelect: 1 },
      { name: "transaction", type: "relation", collectionId: transactions.id, maxSelect: 1 },
      { name: "private", type: "bool" },
      { name: "created_by", type: "relation", collectionId: users.id, maxSelect: 1, required: true },
      { name: "created", type: "autodate", onCreate: true, onUpdate: false },
      { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
    ],
  }));
}, (app) => {
  try { app.delete(app.findCollectionByNameOrId("documents")); } catch (_) {}
});
