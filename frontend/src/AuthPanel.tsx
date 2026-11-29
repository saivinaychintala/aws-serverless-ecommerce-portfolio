import { useState, type FormEvent } from "react";
import { confirmSignIn, signIn, signOut } from "aws-amplify/auth";
import { authConfigured, localDemoMode, setLocalDemoUser } from "./auth";

type Props = {
  user: string | null;
  onSignedIn: (email: string) => void;
  onSignedOut: () => void;
};

export function AuthPanel({ user, onSignedIn, onSignedOut }: Props) {
  const [mode, setMode] = useState<"signin" | "new-password">("signin");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);

  if (!authConfigured && !localDemoMode) {
    return <aside className="auth-card"><p className="eyebrow">Account</p><p>Connect the deployed Cognito User Pool to enable checkout.</p></aside>;
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setMessage("");
    setBusy(true);
    try {
      if (localDemoMode) {
        setLocalDemoUser(email);
        onSignedIn(email);
      } else if (mode === "new-password") {
        await confirmSignIn({ challengeResponse: password });
        onSignedIn(email);
      } else {
        const result = await signIn({ username: email, password });
        if (result.nextStep.signInStep === "CONFIRM_SIGN_IN_WITH_NEW_PASSWORD_REQUIRED") {
          setPassword("");
          setMode("new-password");
          setMessage("Choose a new password to finish setting up this demo account.");
        } else {
          onSignedIn(email);
        }
      }
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Authentication could not be completed.");
    } finally {
      setBusy(false);
    }
  }

  async function logout() {
    if (localDemoMode) setLocalDemoUser(null);
    else await signOut();
    onSignedOut();
  }

  if (user) {
    return (
      <aside className="auth-card signed-in">
        <div><p className="eyebrow">Signed in</p><strong>{user}</strong></div>
        <button className="text-button" onClick={logout}>Sign out</button>
      </aside>
    );
  }

  return (
    <aside className="auth-card">
      <p className="eyebrow">{localDemoMode ? "Local demo sign-in" : mode === "new-password" ? "Set your password" : "Your account"}</p>
      <form onSubmit={submit}>
        <label>Email<input autoComplete="email" type="email" value={email} onChange={(event) => setEmail(event.target.value)} required /></label>
        <label>{mode === "new-password" ? "New password" : "Password"}<input autoComplete={mode === "new-password" ? "new-password" : "current-password"} type="password" minLength={8} value={password} onChange={(event) => setPassword(event.target.value)} required /></label>
        <button className="dark-button" disabled={busy}>{busy ? "Please wait…" : mode === "new-password" ? "Save password" : "Sign in"}</button>
      </form>
      {message && <p className="form-message" role="status">{message}</p>}
      <p className="form-note">{localDemoMode ? "Sign-in is simulated in this browser. No AWS account or cloud service is contacted." : "Demo accounts are created by an administrator. Use a test email only; this demo stores no payment details."}</p>
    </aside>
  );
}
