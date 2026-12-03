import { useEffect, useState } from "react";
import { ApiError, decideCase, getCase, type CaseDetail } from "../api";
import { COURSES, EVENT_LABEL, dateTime, shortDate } from "../format";
import { StatusBadge } from "./StatusBadge";

interface Props {
  caseId: string;
  canDecide: boolean;
  onBack: () => void;
}

export function CaseDetailView({ caseId, canDecide, onBack }: Props) {
  const [detail, setDetail] = useState<CaseDetail>();
  const [error, setError] = useState<string>();
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState(false);
  const [reloadKey, setReloadKey] = useState(0);

  useEffect(() => {
    let active = true;
    getCase(caseId)
      .then((d) => {
        if (!active) return;
        setDetail(d);
        setError(undefined);
      })
      .catch((e: unknown) => active && setError(e instanceof Error ? e.message : String(e)));
    return () => {
      active = false;
    };
  }, [caseId, reloadKey]);

  async function decide(decision: "APPROVED" | "DENIED") {
    setBusy(true);
    setError(undefined);
    try {
      await decideCase(caseId, decision, note);
      // The workflow records the decision a moment after it resumes.
      await new Promise((r) => setTimeout(r, 1500));
      setReloadKey((k) => k + 1);
    } catch (e) {
      setError(e instanceof ApiError || e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <section>
      <button className="link" onClick={onBack}>
        ← Back
      </button>

      {error && <p className="error">{error}</p>}
      {!detail && !error && <p className="muted">Loading…</p>}

      {detail && (
        <>
          <div className="detail-header">
            <h2>{detail.case.caseId}</h2>
            <StatusBadge status={detail.case.status} />
          </div>

          <dl className="facts">
            <dt>Student</dt>
            <dd>
              {detail.case.studentName} ({detail.case.studentEmail})
            </dd>
            <dt>Course</dt>
            <dd>{COURSES[detail.case.courseCode] ?? detail.case.courseCode}</dd>
            <dt>Employer</dt>
            <dd>{detail.case.employerName}</dd>
            <dt>Position</dt>
            <dd>{detail.case.jobTitle}</dd>
            <dt>Dates</dt>
            <dd>
              {shortDate(detail.case.startDate)} to {shortDate(detail.case.endDate)}
            </dd>
            <dt>Hours per week</dt>
            <dd>{detail.case.hoursPerWeek}</dd>
            {detail.case.status === "APPROVED" && (
              <>
                <dt>Student records</dt>
                <dd>
                  {detail.case.sisRecordId ? (
                    <>Recorded as {detail.case.sisRecordId}</>
                  ) : (
                    <span className="muted">Sync pending</span>
                  )}
                </dd>
              </>
            )}
          </dl>

          {detail.approvalLetterUrl && (
            <p>
              <a className="button" href={detail.approvalLetterUrl} target="_blank" rel="noreferrer">
                Download approval letter (PDF)
              </a>
              <span className="muted small"> Link expires in 5 minutes.</span>
            </p>
          )}

          {canDecide && detail.case.status === "PENDING_REVIEW" && (
            <div className="decision">
              <h3>Decision</h3>
              <label>
                Note (required to deny)
                <textarea value={note} onChange={(e) => setNote(e.target.value)} rows={3} maxLength={1000} />
              </label>
              <div className="actions">
                <button className="approve" disabled={busy} onClick={() => void decide("APPROVED")}>
                  Approve
                </button>
                <button className="deny" disabled={busy || note.trim() === ""} onClick={() => void decide("DENIED")}>
                  Deny
                </button>
              </div>
            </div>
          )}

          <h3>History</h3>
          <ol className="history">
            {detail.history.map((h) => (
              <li key={h.at + h.type}>
                <strong>{EVENT_LABEL[h.type] ?? h.type}</strong>
                {h.actorName && <> by {h.actorName}</>}
                <span className="muted"> · {dateTime(h.at)}</span>
                {h.note && <blockquote>{h.note}</blockquote>}
              </li>
            ))}
          </ol>
        </>
      )}
    </section>
  );
}
