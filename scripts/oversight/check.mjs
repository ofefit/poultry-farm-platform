// Daily oversight check for the poultry farm platform.
// Read only: signs in with the auditor login and only runs SELECT queries.
// Emails the result. Runs each morning from .github/workflows/daily-oversight.yml.

import { createClient } from '@supabase/supabase-js';
import nodemailer from 'nodemailer';

const env = (name) => {
  const v = process.env[name];
  if (!v) throw new Error(`Missing secret ${name}`);
  return v;
};

const db = createClient(env('SUPABASE_URL'), env('SUPABASE_PUBLISHABLE_KEY'), {
  auth: { persistSession: false, autoRefreshToken: false }
});

const { error: signInError } = await db.auth.signInWithPassword({
  email: env('AUDITOR_EMAIL'),
  password: env('AUDITOR_PASSWORD')
});
if (signInError) throw new Error('Sign-in failed: ' + signInError.message);

// ---------- dates (the farm is on UTC+0, so UTC is local time) ----------
const todayISO = new Date().toISOString().slice(0, 10);
const shift = (iso, days) => {
  const d = new Date(iso + 'T00:00:00Z');
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
};
const yesterday = shift(todayISO, -1);

const problems = [];   // needs attention
const notes = [];      // for information
const unreadable = []; // could not read a table

// Runs a query. If it fails, records it instead of stopping, so the rest still runs.
async function read(label, query) {
  const { data, error } = await query;
  if (error) {
    unreadable.push(`${label}: ${error.message}`);
    return [];
  }
  return data ?? [];
}

// ---------- coops and flocks ----------
const flocks = await read('flocks', db.from('flocks')
  .select('id, code, coop_id, bird_type, placed_count, status').eq('status', 'active'));
const coops = await read('coops', db.from('coops').select('id, code'));
const codeOf = (coopId) => (coops.find((c) => c.id === coopId)?.code) ?? `coop ${coopId}`;
const activeCoopIds = [...new Set(flocks.map((f) => f.coop_id))];

// ---------- 1. Daily record for every coop with birds ----------
const dailyYesterday = await read('daily_checks', db.from('daily_checks')
  .select('coop_id').eq('record_date', yesterday));
const dailyCoops = new Set(dailyYesterday.map((r) => r.coop_id));
for (const id of activeCoopIds) {
  if (!dailyCoops.has(id)) problems.push(`No daily check recorded for ${codeOf(id)} on ${yesterday}.`);
}

// ---------- 2. Mortality yesterday ----------
const deathsYesterday = await read('mortality', db.from('mortality')
  .select('coop_id, deaths, cause').eq('record_date', yesterday));
for (const d of deathsYesterday) {
  const flock = flocks.find((f) => f.coop_id === d.coop_id);
  const placed = Number(flock?.placed_count ?? 0);
  const threshold = Math.max(5, placed * 0.01);
  if (Number(d.deaths) >= threshold) {
    problems.push(`${codeOf(d.coop_id)} lost ${d.deaths} bird(s) on ${yesterday} (cause: ${d.cause ?? 'not recorded'}).`);
  } else {
    notes.push(`${codeOf(d.coop_id)}: ${d.deaths} bird(s) lost on ${yesterday}.`);
  }
}

// ---------- 3. Eggs: layer coops with no record, and a sharp fall ----------
const layerCoops = [...new Set(flocks.filter((f) => f.bird_type === 'layer').map((f) => f.coop_id))];
const eggsRecent = await read('egg_collections', db.from('egg_collections')
  .select('coop_id, record_date, total_eggs').gte('record_date', shift(todayISO, -8)));
for (const id of layerCoops) {
  const rows = eggsRecent.filter((r) => r.coop_id === id);
  const yRow = rows.find((r) => r.record_date === yesterday);
  if (!yRow) {
    problems.push(`No egg count recorded for ${codeOf(id)} on ${yesterday}.`);
    continue;
  }
  const prior = rows.filter((r) => r.record_date < yesterday);
  if (prior.length >= 3) {
    const avg = prior.reduce((s, r) => s + Number(r.total_eggs), 0) / prior.length;
    if (avg > 0 && Number(yRow.total_eggs) < avg * 0.7) {
      problems.push(`${codeOf(id)} laid ${yRow.total_eggs} eggs on ${yesterday}, about ${Math.round(avg)} a day before.`);
    }
  }
}

// ---------- 4. Expenses waiting for approval ----------
const pending = await read('expenses', db.from('expenses')
  .select('id').eq('approval_status', 'pending'));
if (pending.length) problems.push(`${pending.length} expense(s) waiting for director approval.`);

// ---------- 5. Vet visits: reports and follow-ups ----------
const vet = await read('vet_visits', db.from('vet_visits')
  .select('clinic_name, visit_on, report_received, follow_up_on, follow_up_done'));
for (const v of vet) {
  if (!v.report_received && v.visit_on < shift(todayISO, -7)) {
    problems.push(`Vet report from ${v.clinic_name} (visit ${v.visit_on}) not received after 7 days.`);
  }
  if (v.follow_up_on && !v.follow_up_done) {
    if (v.follow_up_on < todayISO) problems.push(`Vet follow-up with ${v.clinic_name} was due ${v.follow_up_on}.`);
    else if (v.follow_up_on <= shift(todayISO, 7)) notes.push(`Vet follow-up with ${v.clinic_name} due ${v.follow_up_on}.`);
  }
}

// ---------- 6. Lab samples with no result after 14 days ----------
const labs = await read('lab_samples', db.from('lab_samples')
  .select('sample_type, sent_to, coop_id, sent_on, result').is('result', null));
for (const s of labs) {
  if (s.sent_on <= shift(todayISO, -14)) {
    problems.push(`${s.sample_type} sample from ${codeOf(s.coop_id)} sent to ${s.sent_to} on ${s.sent_on} has no result.`);
  }
}

// ---------- 7. Audit trail: deletes and yesterday's activity ----------
const sinceISO = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
const audit = await read('audit_log', db.from('audit_log')
  .select('table_name, action, changed_by_name, changed_at').gte('changed_at', sinceISO));
const deletes = audit.filter((a) => a.action === 'DELETE');
for (const d of deletes) {
  problems.push(`A record was DELETED in ${d.table_name} at ${d.changed_at} by ${d.changed_by_name ?? 'unknown'}.`);
}
const byTable = {};
for (const a of audit) byTable[a.table_name] = (byTable[a.table_name] ?? 0) + 1;
const activity = Object.entries(byTable).map(([t, n]) => `${t}: ${n}`).join(', ') || 'none';
notes.push(`Changes in the last 24 hours: ${activity}.`);

// ---------- report ----------
if (unreadable.length) {
  problems.unshift(...unreadable.map((u) => `Could not read: ${u}`));
}

const count = problems.length;
const subject = `Farm check ${todayISO}: ${count === 0 ? 'all clear' : `${count} item(s) need attention`}`;
const lines = [
  `Farm platform daily check for ${todayISO} (records checked for ${yesterday}).`,
  '',
  count === 0 ? 'Nothing needs attention.' : 'Needs attention:',
  ...problems.map((p) => `- ${p}`),
  '',
  'For information:',
  ...(notes.length ? notes.map((n) => `- ${n}`) : ['- Nothing to note.']),
  '',
  'This check only reads the records. It changes nothing.'
];
const text = lines.join('\n');
console.log(subject);
console.log(text);

const transport = nodemailer.createTransport({
  service: 'gmail',
  auth: { user: env('SMTP_USER'), pass: env('SMTP_PASS') }
});
await transport.sendMail({
  from: env('SMTP_USER'),
  to: env('REPORT_TO'),
  subject,
  text
});
console.log('Report sent.');
