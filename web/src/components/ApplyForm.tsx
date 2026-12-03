import { useState, type FormEvent } from "react";
import { submitCase } from "../api";
import { COURSES } from "../format";

export function ApplyForm({ onSubmitted }: { onSubmitted: (caseId: string) => void }) {
  const [error, setError] = useState<string>();
  const [busy, setBusy] = useState(false);

  async function handleSubmit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const form = new FormData(e.currentTarget);
    setBusy(true);
    setError(undefined);
    try {
      const { caseId } = await submitCase({
        courseCode: String(form.get("courseCode")),
        employerName: String(form.get("employerName")),
        jobTitle: String(form.get("jobTitle")),
        startDate: String(form.get("startDate")),
        endDate: String(form.get("endDate")),
        hoursPerWeek: Number(form.get("hoursPerWeek")),
      });
      onSubmitted(caseId);
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className="apply" onSubmit={(e) => void handleSubmit(e)}>
      <h2>Apply for CPT</h2>
      <label>
        Course
        <select name="courseCode" required defaultValue="INT501">
          {Object.entries(COURSES).map(([code, name]) => (
            <option key={code} value={code}>
              {name}
            </option>
          ))}
        </select>
      </label>
      <label>
        Employer
        <input name="employerName" required minLength={2} maxLength={200} />
      </label>
      <label>
        Position
        <input name="jobTitle" required minLength={2} maxLength={200} />
      </label>
      <div className="row">
        <label>
          Start date
          <input name="startDate" type="date" required />
        </label>
        <label>
          End date
          <input name="endDate" type="date" required />
        </label>
        <label>
          Hours per week
          <input name="hoursPerWeek" type="number" min={1} max={40} defaultValue={20} required />
        </label>
      </div>
      {error && <p className="error">{error}</p>}
      <button type="submit" disabled={busy}>
        {busy ? "Submitting…" : "Submit application"}
      </button>
    </form>
  );
}
