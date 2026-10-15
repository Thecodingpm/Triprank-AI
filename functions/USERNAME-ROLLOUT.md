# Unique name rollout — preserve existing accounts
Unique-name registry activated on 2026-10-10. The exact deployed name-only rules are preserved in `../firestore.username-rollout.rules`; the broader `../firestore.rules` still contains unrelated changes and must not be deployed blindly. Existing profile names were verified unchanged (4,245 accounts). Legacy `.` and `..` names are preserved but omitted from reservations because Firestore forbids those document IDs and new names require at least four characters.

Existing accounts, names, and duplicates remain unchanged. Create legacy reservations from users; the migration never updates or renames a user. New clients cannot claim a reserved name. Each existing owner may keep their name or choose a new one. A duplicated legacy name becomes available only when its last owner leaves.

1. Use authorized Application Default Credentials with GOOGLE_CLOUD_PROJECT=triprank-46696.
2. Run `node scripts/migrate-usernames.js` from functions for a read-only report. Duplicate legacy names are supported; conflicting existing reservations stop activation.
3. Review deployed versus local rules. The local file also contains other security changes; do not deploy those without assessing existing clients. Back up live rules first.
4. Coordinate the updated app release with reviewed name rules, then run migration with `--apply`. It creates reservations only and keeps config/username_registry inactive if interrupted. Rerun after resolving the cause.
5. When config/username_registry.ready is true, release and verify with two real accounts. New claims and renames require transactions; old clients cannot use their previous non-atomic name-writing path.

Availability uses server reads. New claim plus old release is atomic. Failed claims never update the local identity. Legacy duplicate memberships cannot be added by clients, and owners cannot remove each other.
