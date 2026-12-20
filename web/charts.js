// SysPet charts - the live graph and the mood timeline.
// Both are SVG drawings built by hand from history.csv. Plain JS, no libraries.

const GRAPH_SECONDS = 5 * 60;       // same 5-minute window the brain uses
const TIMELINE_SECONDS = 60 * 60;   // the last hour
const GAP_SECONDS = 30;             // longer silence = the collector was off

const SERIES = [
  { key: "cpu",  name: "CPU",       color: "#3987e5" },
  { key: "mem",  name: "Memory",    color: "#d95926" },
  { key: "disk", name: "Disk free", color: "#199e70" },
];

let samples = [];   // the last hour: {epoch, cpu, mem, disk, mood}

// ---------- the data ----------

// Turn the text of history.csv into samples. A damaged row (or the header)
// has no valid time in column 1, so it is skipped.
function parseHistory(text) {
  const rows = [];
  for (const line of text.split("\n")) {
    const c = line.split(",");
    const epoch = Number(c[0]);
    if (c.length < 12 || !(epoch > 0)) continue;
    rows.push({ epoch: epoch, cpu: Number(c[3]), mem: Number(c[4]),
                disk: Number(c[5]), mood: c[11].trim() });
  }
  return rows;
}

// history.csv grows all day, so we download it only once. After that we add
// the newest measurement from current.json. If we missed some (for example the
// tab was in the background), we download the file again to fill the hole.
async function updateSamples(current) {
  const last = samples[samples.length - 1];
  if (!last || current.epoch - last.epoch > current.interval * 3) {
    samples = parseHistory(await getText("data/history.csv"));
  } else if (current.epoch > last.epoch) {
    samples.push({ epoch: current.epoch, cpu: current.cpu_pct,
                   mem: current.mem_pct, disk: current.disk_free_pct,
                   mood: current.mood });
  }
  samples = samples.filter((s) => s.epoch > current.epoch - TIMELINE_SECONDS);
}

// ---------- SVG helper ----------

function addShape(svg, type, attributes, text) {
  const shape = document.createElementNS("http://www.w3.org/2000/svg", type);
  for (const name in attributes) shape.setAttribute(name, attributes[name]);
  if (text) shape.textContent = text;
  svg.appendChild(shape);
  return shape;
}

// ---------- live graph: CPU, memory and free disk, last 5 minutes ----------

// The drawing area inside the 640 x 290 SVG.
const LEFT = 44, RIGHT = 630, TOP = 12, BOTTOM = 260;

function graphX(epoch, now) {
  return RIGHT - (now - epoch) / GRAPH_SECONDS * (RIGHT - LEFT);
}
function graphY(percent) {
  return BOTTOM - percent / 100 * (BOTTOM - TOP);
}

function drawGraph(now, limits) {
  const svg = document.getElementById("graph");
  const points = samples.filter((s) => s.epoch >= now - GRAPH_SECONDS);
  svg.innerHTML = "";

  for (let p = 0; p <= 100; p += 25) {
    addShape(svg, "line", { x1: LEFT, x2: RIGHT, y1: graphY(p), y2: graphY(p), class: "grid" });
    addShape(svg, "text", { x: LEFT - 6, y: graphY(p) + 4, "text-anchor": "end" }, p + "%");
  }
  addShape(svg, "text", { x: LEFT, y: 280 }, "5 min ago");
  addShape(svg, "text", { x: RIGHT, y: 280, "text-anchor": "end" }, "now");

  // Dashed line: the CPU limit. When blue crosses it, Sudo is Tired.
  if (limits) {
    const y = graphY(limits.tired_cpu);
    addShape(svg, "line", { x1: LEFT, x2: RIGHT, y1: y, y2: y, class: "limit-line" });
    addShape(svg, "text", { x: LEFT + 6, y: y - 5 }, "CPU limit " + limits.tired_cpu + "%");
  }

  for (const series of SERIES) {
    // "M" = move the pen, "L" = draw a line to. After a gap we move, so the
    // graph never draws a line over time we did not measure.
    let path = "";
    points.forEach((s, i) => {
      const gap = i === 0 || s.epoch - points[i - 1].epoch > GAP_SECONDS;
      path += (gap ? "M" : "L") + graphX(s.epoch, now).toFixed(1) + " " +
              graphY(s[series.key]).toFixed(1) + " ";
    });
    addShape(svg, "path", { d: path, stroke: series.color, class: "series" });
  }
  drawCrosshair(svg, points, now);
}

// ---------- mouse over the graph: show the exact numbers ----------

let mouseX = null;   // mouse position in SVG units, null = not on the graph

function drawCrosshair(svg, points, now) {
  let shown = points[points.length - 1];       // default: the newest sample
  if (!shown) return;
  if (mouseX !== null) {
    for (const s of points) {
      if (Math.abs(graphX(s.epoch, now) - mouseX) <
          Math.abs(graphX(shown.epoch, now) - mouseX)) shown = s;
    }
    const x = graphX(shown.epoch, now);
    addShape(svg, "line", { x1: x, x2: x, y1: TOP, y2: BOTTOM, class: "crosshair" });
  }
  for (const series of SERIES) {
    setText("key-" + series.key, shown[series.key].toFixed(1) + "%");
  }
  setText("graph-time", mouseX === null ? "now" : clockTime(shown.epoch));
}

function clockTime(epoch) {
  return new Date(epoch * 1000).toLocaleTimeString();
}

// ---------- mood timeline: one coloured block per mood, last hour ----------

function drawTimeline(now) {
  // Join neighbours with the same mood into one block.
  const blocks = [];
  for (const s of samples) {
    const last = blocks[blocks.length - 1];
    if (last && s.epoch - last.end <= GAP_SECONDS) {
      last.end = s.epoch;                      // the old mood lasted until now
      if (last.mood === s.mood) continue;
    }
    blocks.push({ mood: s.mood, start: s.epoch, end: s.epoch });
  }

  const svg = document.getElementById("timeline");
  svg.innerHTML = "";
  const minutes = {};                          // how long each mood lasted
  for (const b of blocks) {
    const color = (FACES[b.mood] || FACES.Happy).color;
    const x = 640 - (now - b.start) / TIMELINE_SECONDS * 640;
    const width = Math.max(2, (b.end - b.start) / TIMELINE_SECONDS * 640);
    const rect = addShape(svg, "rect", { x: x, y: 0, width: width, height: 30, fill: color });
    addShape(rect, "title", {}, b.mood + " " + clockTime(b.start) + " - " + clockTime(b.end));
    minutes[b.mood] = (minutes[b.mood] || 0) + (b.end - b.start) / 60;
  }

  // The legend: only the moods that really happened in this hour.
  const legend = document.getElementById("timeline-legend");
  legend.innerHTML = "";
  for (const mood in minutes) {
    const item = document.createElement("span");
    item.className = "key";
    item.style.setProperty("--key", (FACES[mood] || FACES.Happy).color);
    item.textContent = mood + " " + minutes[mood].toFixed(1) + " min";
    legend.appendChild(item);
  }
}

// ---------- called by app.js ----------

async function drawCharts(current, limits) {
  await updateSamples(current);
  drawGraph(current.epoch, limits);
  drawTimeline(current.epoch);

  // Redraw at once when the mouse moves, without waiting for the next poll.
  const svg = document.getElementById("graph");
  svg.onmousemove = (event) => {
    const box = svg.getBoundingClientRect();
    mouseX = (event.clientX - box.left) / box.width * 640;
    drawGraph(current.epoch, limits);
  };
  svg.onmouseleave = () => {
    mouseX = null;
    drawGraph(current.epoch, limits);
  };
}
