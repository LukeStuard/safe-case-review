import { AdminGetUserCommand, CognitoIdentityProviderClient } from "@aws-sdk/client-cognito-identity-provider";

const cognito = new CognitoIdentityProviderClient({});
const USER_POOL_ID = process.env.USER_POOL_ID!;

/** Name and email from the user directory; never taken from a request body. */
export async function profileOf(username: string): Promise<{ name: string; email: string }> {
  const res = await cognito.send(new AdminGetUserCommand({ UserPoolId: USER_POOL_ID, Username: username }));
  const attr = (n: string) => res.UserAttributes?.find((a) => a.Name === n)?.Value;
  const email = attr("email");
  if (!email) throw new Error(`User ${username} has no email attribute`);
  return { name: attr("name") ?? email, email };
}
