// Runtime configuration for the web client.
//
// backend: 'supabase' — the client talks to a Supabase Edge Function and
//                       watches the room over Supabase Realtime (static hosting).
//          'ws'       — the client connects to the Node WebSocket server that
//                       served it (the Node server overrides this file itself).
window.BK_CONFIG = {
  backend: 'supabase',
  supabaseUrl: 'https://mgxznpcxnqasjkyhmdaq.supabase.co',
  supabaseKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im1neHpucGN4bnFhc2preWhtZGFxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODkzMDU5NTUsImV4cCI6MjEwNDg4MTk1NX0.EzkEPID2J0J5plVksOKjcvVYgLvMNp6an1ODaWIa4f0',
  functionUrl: 'https://mgxznpcxnqasjkyhmdaq.supabase.co/functions/v1/game',
};
