// SysPet page logic: every few seconds, fetch the JSON/log files written by
// the other containers and redraw the pet. Plain JS, no libraries.

const POLL_MS = 3000;

let lastMood = null;      // to notice mood changes
let sentenceIndex = 0;    // to rotate through a mood's sentences
let limits = null;        // from limits.json (written from thresholds.env)

// Fetch helpers. "no-store" stops the browser from showing a cached file -
// these files change every few seconds.
async function getJSON(path) {
  const response = await fetch(path, { cache: "no-store" });
  if (!response.ok) throw new Error(path + " " + response.status);
  return response.json();
}

async function getText(path) {
  const response = await fetch(path, { cache: "no-store" });
  if (!response.ok) return "";
  return response.text();
}

function setText(id, text) {
  document.getElementById(id).textContent = text;
}

function setBar(id, percent) {
  const clamped = Math.max(0, Math.min(100, percent));
  document.getElementById(id).style.width = clamped + "%";
}

// A small mark on the bar where the limit is. The bar turns red past it.
function setLimit(name, limit, isOver, text) {
  document.getElementById(name + "-mark").style.left = limit + "%";
  document.getElementById(name + "-bar").classList.toggle("over", isOver);
  setText(name + "-limit", text);
}

// Parrots repeat things: "CPU high: 91.2%" -> "CPU high! CPU high! Squawk!"
function parrotRepeat(message) {
  const words = message.split(":")[0].trim();
  return words + "! " + words + "! Squawk!";
}

// ---------- the pet ----------

function drawPet(current, latestAlert) {
  const mood = current.mood;
  const face = FACES[mood] || FACES.Happy;

  document.documentElement.style.setProperty("--mood", face.color);
  const faceEl = document.getElementById("face");
  faceEl.textContent = face.art;
  faceEl.className = "face mood-" + mood;

  // The habit: ruffle feathers while the network is busy.
  if (current.net_busy) {
    faceEl.classList.add("ruffling");
    document.getElementById("ruffle").classList.remove("hidden");
  } else {
    document.getElementById("ruffle").classList.add("hidden");
  }

  setText("mood", mood);
  setText("hostname", current.hostname);

  if (mood !== lastMood) {
    sentenceIndex = 0;
    onMoodChange(lastMood, mood);
    lastMood = mood;
  }

  // If something was alerted in the last minute, the parrot repeats it.
  // Otherwise it says one of its mood sentences, changing every poll.
  let speech;
  if (latestAlert && Date.now() / 1000 - latestAlert.epoch < 60) {
    speech = parrotRepeat(latestAlert.message);
  } else {
    speech = face.sentences[sentenceIndex % face.sentences.length];
    sentenceIndex++;
  }
  setText("speech", speech);
}

function drawVitals(current) {
  setText("cpu", current.cpu_pct.toFixed(1) + "%");
  setBar("cpu-bar", current.cpu_pct);
  setText("mem", current.mem_pct.toFixed(1) + "%");
  setBar("mem-bar", current.mem_pct);
  setText("disk", current.disk_free_pct.toFixed(1) + "%");
  setBar("disk-bar", current.disk_free_pct);
  if (limits) {
    setLimit("cpu", limits.tired_cpu, current.cpu_pct > limits.tired_cpu,
      "Tired above " + limits.tired_cpu + "%");
    setLimit("mem", limits.mem_warn, current.mem_pct > limits.mem_warn,
      "Alert above " + limits.mem_warn + "%");
    setLimit("disk", limits.hungry_disk, current.disk_free_pct < limits.hungry_disk,
      "Hungry below " + limits.hungry_disk + "%");
  }
  setText("load", current.load1.toFixed(2));
  setText("net", current.net_rx_kbps + " / " + current.net_tx_kbps + " KB/s");
  setText("temp", current.temp_c === null ? "no sensor" : current.temp_c + " C");
  setText("zombies", current.zombies);
  setText("updated", current.timestamp);

  // If the collector stopped, the numbers would freeze silently - say so.
  const ageSeconds = Date.now() / 1000 - current.epoch;
  const stale = document.getElementById("stale");
  stale.classList.toggle("hidden", ageSeconds < current.interval * 4);
}

// ---------- alerts ----------

// alerts.log lines look like: "2026-12-06 04:20:00 | WARNING | CPU high: 91%"
function parseAlerts(text) {
  const alerts = [];
  for (const line of text.trim().split("\n")) {
    const parts = line.split(" | ");
    if (parts.length < 3) continue;
    alerts.push({
      time: parts[0],
      level: parts[1],
      message: parts.slice(2).join(" | "),
      // "2026-12-06 04:20:00" -> "2026-12-06T04:20:00" so Date can read it.
      epoch: new Date(parts[0].replace(" ", "T")).getTime() / 1000,
    });
  }
  return alerts;
}

function drawAlerts(alerts) {
  const list = document.getElementById("alerts");
  if (alerts.length === 0) return;
  list.innerHTML = "";
  const lastFive = alerts.slice(-5).reverse();   // newest first
  for (const alert of lastFive) {
    const item = document.createElement("li");
    item.className = alert.level;
    item.textContent = alert.time + "  " + alert.level + "  " + alert.message;
    list.appendChild(item);
  }
}

// ---------- brain ----------

function drawPrediction(prediction) {
  const tag = document.getElementById("pred-mood");
  tag.textContent = prediction.predicted_mood;
  const face = FACES[prediction.predicted_mood] || FACES.Happy;
  tag.style.setProperty("--tag", face.color);
  setText("pred-reason", prediction.reason);
  setText("horizon", prediction.horizon_minutes);
}

// ---------- main loop ----------

async function refresh() {
  try {
    limits = await getJSON("data/limits.json");
  } catch (error) {
    // Not written yet: the page works without the limit marks.
  }
  try {
    const alerts = parseAlerts(await getText("data/alerts.log"));
    drawAlerts(alerts);
    const current = await getJSON("data/current.json");
    drawVitals(current);
    drawPet(current, alerts[alerts.length - 1]);
    await drawCharts(current, limits);
  } catch (error) {
    setText("speech", "Squawk? No data yet... no data yet...");
  }
  try {
    drawPrediction(await getJSON("data/prediction.json"));
    drawMemory(await getJSON("data/memory.json"));
  } catch (error) {
    // Brain not started yet: keep the "thinking" text.
  }
}

// ---------- bonus: memory and achievements (written by the brain) ----------

function drawMemory(memory) {
  if (memory.worst_day === "none yet") {
    setText("memory", "Not enough history yet to have a bad day.");
  } else {
    setText("memory", "My worst day of the week is " + memory.worst_day +
      ": " + memory.worst_day_bad_pct + "% of the time something was wrong. " +
      memory.worst_day + "! " + memory.worst_day + "!");
  }
  const list = document.getElementById("achievements");
  list.innerHTML = "";
  for (const a of memory.achievements) {
    const item = document.createElement("li");
    item.className = a.earned ? "earned" : "locked";
    item.textContent = (a.earned ? "[*] " : "[ ] ") + a.name + " - " + a.detail;
    list.appendChild(item);
  }
}

// ---------- bonus: sound when the mood changes ----------
// Browsers only allow sound after the user clicks something, so sound is
// off until the button is pressed. Each mood has its own two-note chirp,
// made with the Web Audio API (built into the browser - no library).

const CHIRPS = {
  Happy: [880, 1175], Tired: [440, 330], Hungry: [660, 660],
  Feverish: [990, 740], Scared: [1400, 1400], Worried: [523, 494],
  Sleeping: [262, 196],
};
let audio = null;

document.getElementById("sound-btn").addEventListener("click", () => {
  if (audio === null) {
    audio = new AudioContext();
    setText("sound-btn", "Sound: on");
    chirp("Happy");
  } else {
    audio.close();
    audio = null;
    setText("sound-btn", "Sound: off");
  }
});

function chirp(mood) {
  if (audio === null) return;
  const notes = CHIRPS[mood] || CHIRPS.Happy;
  notes.forEach((frequency, i) => {
    const osc = audio.createOscillator();
    const gain = audio.createGain();
    osc.type = "triangle";
    osc.frequency.value = frequency;
    const start = audio.currentTime + i * 0.18;
    gain.gain.setValueAtTime(0.2, start);
    gain.gain.exponentialRampToValueAtTime(0.001, start + 0.16);  // fade out
    osc.connect(gain).connect(audio.destination);
    osc.start(start);
    osc.stop(start + 0.17);
  });
}

function onMoodChange(oldMood, newMood) {
  if (oldMood === null) return;           // nothing on the first page load
  chirp(newMood);
  // Sudo hops once (the animation is in style.css).
  const card = document.querySelector(".pet-card");
  card.classList.add("hop");
  setTimeout(() => card.classList.remove("hop"), 800);
}

// ---------- bonus: blinking ----------
// Every 4 seconds, swap open eyes ("^   ^", "o   o", "@   @") for closed
// ones ("-   -") for a moment. Scared is not in the list: it stares.

setInterval(() => {
  const face = FACES[lastMood];
  if (!face || lastMood === "Scared") return;
  const faceEl = document.getElementById("face");
  faceEl.textContent = face.art.replace(/([\^o@])   \1/, "-   -");
  setTimeout(() => { faceEl.textContent = FACES[lastMood].art; }, 160);
}, 4000);

// ---------- bonus: react to the time of day ----------
// Uses the clock of the person looking at the page.

function updateTimeOfDay() {
  const now = new Date();
  const hour = now.getHours();
  let part, note;
  if (hour >= 5 && hour < 11) {
    part = "morning"; note = "Good morning! Good morning! Time to work.";
  } else if (hour >= 11 && hour < 17) {
    part = "day"; note = "";
  } else if (hour >= 17 && hour < 22) {
    part = "evening"; note = "Evening already... evening already...";
  } else {
    part = "night"; note = "It's late. Sudo keeps one eye open for you.";
  }
  document.body.className = part;
  setText("time-note", note);
  setText("clock", now.toLocaleTimeString());
}

updateTimeOfDay();
setInterval(updateTimeOfDay, 1000);
refresh();
setInterval(refresh, POLL_MS);
