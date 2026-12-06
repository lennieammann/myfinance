/// <reference path="../pb_data/types.d.ts" />

// Keine öffentliche Registrierung: Benutzer werden nur im Admin-Dashboard angelegt.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.createRule = null;
  app.save(users);
}, (app) => {
  const users = app.findCollectionByNameOrId("users");
  users.createRule = "";
  app.save(users);
});
