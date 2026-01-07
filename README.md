Honorix is a Clarity smart contract that registers accredited institutions and immutably issues academic credentials and honors to student principals. It aims to reduce credential fraud by enabling on-chain verification of issued degrees and revocations.

## Core Concepts

- Institutions: Principals approved by the contract owner that can issue credentials.
- Credentials: Records issued to student principals with degree metadata (degree level, field, honors, issuance date) and status (active/revoked).
- Verifiability: Anyone can fetch a credential by ID or paginate through a student’s credential IDs to verify provenance and status.

## Key Features

- Owner-managed registry of institutions (add, deactivate, reactivate).
- Institutions issue, update honors, and revoke credentials they created.
- Deterministic credential IDs using an on-chain counter.
- Student index to paginate credential IDs without off-chain indexing.
- Read-only getters for institutions, credentials, counts, and pagination.
- No cross-contract calls or trait usage.

## Project Structure

- contracts/honorix.clar – main contract (200+ lines, no traits/cross-calls)
- Clarinet.toml – Clarinet configuration
- package.json – JS tooling for tests (generated)
- tests/ – placeholder test scaffolding (generated)
- docs/ – PR and commit message templates

## Development

Prerequisites: Clarinet 3.x installed.

Common commands:

- clarinet check – compile and type-check contracts
- clarinet console – local console with Clarity REPL

## Usage Overview

1. Contract owner adds an institution:
   - add-institution(name)
2. Institution issues a credential to a student principal:
   - issue-credential(student, degree, field, honors, issued-at)
3. Institution may update honors for typos or annotations:
   - update-credential-honors(cred-id, honors)
4. Institution may revoke a credential (e.g., for misconduct):
   - revoke-credential(cred-id, reason)
5. Anyone can verify:
   - get-credential(cred-id)
   - verify-credential(cred-id)
   - get-student-credential-ids(student, offset, limit)

Authorization rules are enforced on-chain: only the owner manages institutions; only the issuing institution can update or revoke its credential; only active institutions can issue.

## Safety and Simplicity

- Only necessary state and functions are included to keep the design clean and auditable.
- Fixed-size string types to ensure predictable storage.
- Explicit error codes and helper checks for clarity.

## License

MIT