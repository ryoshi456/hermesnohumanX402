import { run } from "../services/terminal-exec";

/** Run shell command and return { stdout, stderr, exitCode } */
export async function exec(
  cmd: string,
  args: string[],
  cwd?: string
): Promise<{ stdout: string; stderr: string; exitCode: number }> {
  try {
    const proc = Bun.spawn(cmd, { args, cwd });
    let stdout = "";
    let stderr = "";

    proc.stdout.subscribe!({ next: (d) => { stdout += new TextDecoder().decode(d); } });
    proc.stderr.subscribe!({ next: (d) => { stderr += new TextDecoder().decode(d); } });

    const exitCode = await proc.exited;
    return { stdout, stderr, exitCode: exitCode as number };
  } catch (e) {
    return { stdout: "", stderr: String(e), exitCode: -1 };
  }
}
