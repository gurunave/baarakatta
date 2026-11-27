// Where the app finds the multiplayer backend. These match public/config.js in
// the web client. The anon key is a public identifier by design; row level
// security is what protects the data.
const String supabaseUrl = 'https://mgxznpcxnqasjkyhmdaq.supabase.co';
const String supabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im1neHpucGN4bnFhc2preWhtZGFxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODkzMDU5NTUsImV4cCI6MjEwNDg4MTk1NX0.EzkEPID2J0J5plVksOKjcvVYgLvMNp6an1ODaWIa4f0';
const String functionUrl = '$supabaseUrl/functions/v1/game';

/// Invite links point at the web client, which anyone can open without installing.
const String inviteBaseUrl = 'https://baarakatta-8q0w.netlify.app/';
