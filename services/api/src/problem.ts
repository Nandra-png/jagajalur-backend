/** RFC 9457 problem+json. Never includes stack traces or SQL. */
export class Problem extends Error {
  constructor(
    readonly status: number,
    readonly title: string,
    readonly detail: string,
    readonly extra: Record<string, unknown> = {},
  ) {
    super(detail);
  }
}

export const problem = {
  badRequest: (detail: string, extra?: Record<string, unknown>) =>
    new Problem(400, "Bad Request", detail, extra),
  unauthorized: (detail = "Authentication required") =>
    new Problem(401, "Unauthorized", detail),
  forbidden: (detail = "Not allowed for this role") =>
    new Problem(403, "Forbidden", detail),
  notFound: (detail = "Not found") => new Problem(404, "Not Found", detail),
  conflict: (detail: string, extra?: Record<string, unknown>) =>
    new Problem(409, "Conflict", detail, extra),
  tooMany: (detail: string) => new Problem(429, "Too Many Requests", detail),
  internal: (detail = "Unexpected error") =>
    new Problem(500, "Internal Server Error", detail),
};

export function toBody(p: Problem): Record<string, unknown> {
  return {
    type: "about:blank",
    title: p.title,
    status: p.status,
    detail: p.detail,
    ...p.extra,
  };
}
