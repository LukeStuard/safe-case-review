import { useEffect, useState } from "react";
import { listCases, type CaseSummary } from "../api";
import { ApplyForm } from "./ApplyForm";
import { CaseDetailView } from "./CaseDetailView";
import { CaseTable } from "./CaseTable";

export function StudentHome() {
  const [cases, setCases] = useState<CaseSummary[]>([]);
  const [error, setError] = useState<string>();
  const [openCase, setOpenCase] = useState<string>();
  const [applying, setApplying] = useState(false);
  const [reloadKey, setReloadKey] = useState(0);
  const reload = () => setReloadKey((k) => k + 1);

  useEffect(() => {
    let active = true;
    listCases()
      .then((r) => {
        if (!active) return;
        setCases(r.cases);
        setError(undefined);
      })
      .catch((e: unknown) => active && setError(e instanceof Error ? e.message : String(e)));
    return () => {
      active = false;
    };
  }, [reloadKey]);

  if (openCase) {
    return (
      <CaseDetailView
        caseId={openCase}
        canDecide={false}
        onBack={() => {
          setOpenCase(undefined);
          reload();
        }}
      />
    );
  }

  if (applying) {
    return (
      <section>
        <button className="link" onClick={() => setApplying(false)}>
          ← Back
        </button>
        <ApplyForm
          onSubmitted={(caseId) => {
            setApplying(false);
            setOpenCase(caseId);
          }}
        />
      </section>
    );
  }

  return (
    <section>
      <div className="section-header">
        <h2>My CPT applications</h2>
        <button onClick={() => setApplying(true)}>New application</button>
      </div>
      {error && <p className="error">{error}</p>}
      <CaseTable cases={cases} showStudent={false} onOpen={setOpenCase} empty="You haven't applied yet." />
    </section>
  );
}
