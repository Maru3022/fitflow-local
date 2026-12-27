# FitFlow Block 5 Security Acceptance

Block 5 performs hosted, isolated security checks against the pinned FitFlow runtime.

## Authentication and authorization

- Missing, malformed, and expired bearer tokens return HTTP 401.
- The profile owner can access its own profile.
- A USER cannot read another user's profile, access another user's training plan, or enumerate users.
- Non-admin role boundaries are tested through the public API Gateway.
- Direct requests to Training-Service and Trains-Service cannot forge Gateway identity headers without the internal shared secret.

## API security

- Invalid training payloads return controlled HTTP 400 responses.
- Error bodies are checked against stack traces and implementation-sensitive text.
- Trusted and untrusted CORS origins are checked through preflight requests.
- Sensitive Gateway management endpoints are checked for public exposure.
- Training-Service and Trains-Service management endpoints are checked from inside the isolated service network.
- Ephemeral PostgreSQL, JWT, and internal Gateway secrets are checked against container logs.

## Runtime boundaries

The checks run in a unique ephemeral Docker Compose project. They use ephemeral
credentials and named volumes, and the workflow verifies that no named volume
set changes during the run.
