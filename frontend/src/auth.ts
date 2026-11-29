import { Amplify } from "aws-amplify";

const userPoolId = import.meta.env.VITE_COGNITO_USER_POOL_ID as string | undefined;
const userPoolClientId = import.meta.env.VITE_COGNITO_CLIENT_ID as string | undefined;

export const authConfigured = Boolean(userPoolId && userPoolClientId);
export const localDemoMode = import.meta.env.DEV && import.meta.env.VITE_LOCAL_DEMO === "true";
const localDemoUserKey = "fieldgoods:local-demo-user";

export function getLocalDemoUser() {
  return localDemoMode ? localStorage.getItem(localDemoUserKey) : null;
}

export function setLocalDemoUser(email: string | null) {
  if (!localDemoMode) return;
  if (email) localStorage.setItem(localDemoUserKey, email);
  else localStorage.removeItem(localDemoUserKey);
}

if (authConfigured) {
  Amplify.configure({
    Auth: {
      Cognito: {
        userPoolId: userPoolId!,
        userPoolClientId: userPoolClientId!,
        loginWith: { email: true },
      },
    },
  });
}
