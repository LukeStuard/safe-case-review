import { useEffect, useState } from "react";
import { completeSignIn, currentSession, signIn, signOut, type Session } from "./auth";
import { loadConfig } from "./config";
import { StaffHome } from "./components/StaffHome";
import { StudentHome } from "./components/StudentHome";

type Phase = { kind: "loading" } | { kind: "error"; message: string } | { kind: "ready"; session?: Session };

export default function App() {
  const [phase, setPhase] = useState<Phase>({ kind: "loading" });

  useEffect(() => {
    (async () => {
      try {
        await loadConfig();
        await completeSignIn();
        setPhase({ kind: "ready", session: currentSession() });
      } catch (e) {
        setPhase({ kind: "error", message: e instanceof Error ? e.message : String(e) });
      }
    })();
  }, []);

  const session = phase.kind === "ready" ? phase.session : undefined;
  const isStaff = session?.groups.includes("staff") ?? false;

  return (
    <>
      <div className="demo-banner">Portfolio demo. All people, organizations, and cases are fictional.</div>
      <header className="topbar">
        <span className="brand">Safe Case Review</span>
        {session && (
          <span className="who">
            {session.name} · {isStaff ? "Staff" : "Student"}
            <button className="link" onClick={signOut}>
              Sign out
            </button>
          </span>
        )}
      </header>

      <main>
        {phase.kind === "loading" && <p className="muted">Loading…</p>}
        {phase.kind === "error" && (
          <div className="card">
            <p className="error">{phase.message}</p>
            <button onClick={() => void signIn()}>Sign in again</button>
          </div>
        )}
        {phase.kind === "ready" && !session && (
          <div className="card signin">
            <h1>Curricular Practical Training</h1>
            <p>Students apply for CPT work authorization. Staff review and approve or deny each case.</p>
            <button onClick={() => void signIn()}>Sign in</button>
          </div>
        )}
        {session && (isStaff ? <StaffHome /> : <StudentHome />)}
      </main>
    </>
  );
}
