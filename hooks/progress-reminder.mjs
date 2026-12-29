import fs from "node:fs";

const PROGRESS_RE = /\[AGY_PROGRESS\|(\d{1,3})%\|([^\]]+)\]/g;
const REMINDER_TAG = "[AGY_PROGRESS_HOOK]";
const MAX_TAIL_BYTES = 128 * 1024;
const MIN_PLANNERS_BEFORE_REMIND = 2;
const MIN_GAP_WITHOUT_PROGRESS = 2;

function readStdin() {
  return new Promise((resolve) => {
    let data = "";
    process.stdin.setEncoding("utf8");
    process.stdin.on("data", (chunk) => {
      data += chunk;
    });
    process.stdin.on("end", () => resolve(data));
    process.stdin.on("error", () => resolve(data));
  });
}

function readTailLines(filePath) {
  const stat = fs.statSync(filePath);
  const start = Math.max(0, stat.size - MAX_TAIL_BYTES);
  const length = stat.size - start;
  const fd = fs.openSync(filePath, "r");
  try {
    const buf = Buffer.alloc(length);
    fs.readSync(fd, buf, 0, length, start);
    const text = buf.toString("utf8").replace(/^\uFEFF/, "");
    const lines = text.split(/\r?\n/);
    // Drop possibly truncated first line when seeking mid-file
    if (start > 0 && lines.length > 0) {
      lines.shift();
    }
    return lines.filter((l) => l.trim().length > 0);
  } finally {
    fs.closeSync(fd);
  }
}

function analyzeCurrentTurn(transcriptPath) {
  if (!transcriptPath || !fs.existsSync(transcriptPath)) {
    return null;
  }

  const lines = readTailLines(transcriptPath);
  const entries = [];
  for (const line of lines) {
    try {
      entries.push(JSON.parse(line));
    } catch {
      // Ignore malformed/partial lines
    }
  }

  // Find the start of the current user turn (-1 if scrolled above tail window)
  let turnStartIdx = -1;
  for (let i = entries.length - 1; i >= 0; i--) {
    if (entries[i]?.type === "USER_INPUT" && entries[i]?.source === "USER_EXPLICIT") {
      turnStartIdx = i;
      break;
    }
  }

  const turnEntries = entries.slice(turnStartIdx + 1);
  let plannerCount = 0;
  let plannersSinceProgress = 0;
  let lastPercent = null;
  let lastStage = null;
  let plannersSinceReminder = Infinity;

  for (const entry of turnEntries) {
    const content = typeof entry?.content === "string" ? entry.content : "";

    if (entry?.type === "SYSTEM_MESSAGE" && content.includes(REMINDER_TAG)) {
      plannersSinceReminder = 0;
      continue;
    }

    if (entry?.type === "PLANNER_RESPONSE") {
      plannerCount += 1;
      plannersSinceReminder += 1;

      let matchedInThisStep = false;
      PROGRESS_RE.lastIndex = 0;
      let match;
      while ((match = PROGRESS_RE.exec(content)) !== null) {
        lastPercent = Number(match[1]);
        lastStage = match[2].trim();
        matchedInThisStep = true;
      }

      if (matchedInThisStep) {
        plannersSinceProgress = 0;
      } else {
        plannersSinceProgress += 1;
      }
    }
  }

  return {
    plannerCount,
    plannersSinceProgress,
    plannersSinceReminder,
    lastPercent,
    lastStage,
  };
}

function buildReminder(state, invocationNum) {
  if (state && state.lastPercent !== null) {
    const nextMin = Math.min(99, state.lastPercent + 1);
    return (
      `${REMINDER_TAG} 当前任务已连续推进多步且近期未更新阶段进度` +
      `（上次汇报：${state.lastPercent}%｜${state.lastStage}）。` +
      `若接下来仍需调用工具进入新阶段或已有阶段性进展，请先输出一条 ` +
      `**[AGY_PROGRESS|<百分比，建议≥${nextMin}%>%|<简短阶段标题>]**，` +
      `空一行后再写 1-2 句关键细节；若本轮即可直接给出最终答复，则直接总结即可。`
    );
  }

  return (
    `${REMINDER_TAG} 当前已进入多步骤工具执行流程（第 ${invocationNum} 轮思考）且尚未输出阶段进度。` +
    `若接下来仍需继续调用工具推进任务，请先输出一条 ` +
    `**[AGY_PROGRESS|<百分比>%|<简短阶段标题>]**，空一行后再写 1-2 句关键步骤详情` +
    `（说明已完成什么、正在查看/修改的具体目标及下一步意图）；` +
    `若本轮即可直接给出最终答复，则无需添加进度标记。`
  );
}

async function main() {
  const raw = await readStdin();
  if (!raw.trim()) {
    process.stdout.write("{}");
    return;
  }

  const input = JSON.parse(raw);
  const invocationNum = Number(input?.invocationNum ?? 0);
  const state = analyzeCurrentTurn(input?.transcriptPath);

  let shouldRemind = false;
  if (state) {
    shouldRemind =
      state.plannerCount >= MIN_PLANNERS_BEFORE_REMIND &&
      state.plannersSinceProgress >= MIN_GAP_WITHOUT_PROGRESS &&
      state.plannersSinceReminder >= MIN_GAP_WITHOUT_PROGRESS;
  } else {
    shouldRemind = invocationNum >= 2 && (invocationNum - 2) % 3 === 0;
  }

  if (!shouldRemind) {
    process.stdout.write("{}");
    return;
  }

  const output = {
    injectSteps: [
      {
        systemMessage: {
          systemMessage: buildReminder(state, invocationNum),
        },
      },
    ],
  };

  process.stdout.write(JSON.stringify(output));
}

main().catch(() => {
  process.stdout.write("{}");
});
