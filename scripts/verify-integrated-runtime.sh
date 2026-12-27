#!/usr/bin/env bash
set -Eeuo pipefail
trap 'status=$?; printf "::error file=%s,line=%s::script command failed (exit %s)\\n" "${BASH_SOURCE[0]}" "$LINENO" "$status"; exit "$status"' ERR

: "${E2E_PROJECT_NAME:?missing isolated FitFlow project name}"
: "${RUNNER_TEMP:?missing runner temporary directory}"

gateway_url=http://127.0.0.1:18075
frontend_url=http://127.0.0.1:18080
compose=(docker compose -f compose.eureka-e2e.yaml)

suffix="$(openssl rand -hex 8)"
username="block3_${suffix}"
email="${username}@example.test"
password="$(openssl rand -hex 24)"

register_json="$(curl -sS --fail --connect-timeout 3 --max-time 20 \
  -H 'Content-Type: application/json' \
  -d "{\"username\":\"$username\",\"email\":\"$email\",\"fullName\":\"Block 3 Runtime\",\"password\":\"$password\"}" \
  "$gateway_url/api/v1/auth/register")"
token="$(printf '%s' "$register_json" | jq -er '.accessToken')"
user_id="$(printf '%s' "$register_json" | jq -er '.user.id')"
echo "Real user registration returned access token for user $user_id"

login_json="$(curl -sS --fail --connect-timeout 3 --max-time 20 \
  -H 'Content-Type: application/json' \
  -d "{\"login\":\"$username\",\"password\":\"$password\"}" \
  "$gateway_url/api/v1/auth/login")"
login_token="$(printf '%s' "$login_json" | jq -er '.accessToken')"
test -n "$login_token"
echo "Real login returned a valid access token"

training_date="$(date -u +%F)"
training_create="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-training-created.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $token" \
  -d "{\"training_date\":\"$training_date\",\"training_name\":\"Block 3 integrated workout\",\"training_status\":\"PLANNED\",\"durationMinutes\":45,\"sets\":[]}" \
  "$gateway_url/api/v1/trainings")"
test "$training_create" = "202"
training_id="$(cat "$RUNNER_TEMP/block3-training-created.json" | tr -d '"')"
training_get_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-training-get.json" -w '%{http_code}' \
  -H "Authorization: Bearer $token" \
  "$gateway_url/api/v1/trainings/$training_id")"
test "$training_get_status" = "200"
jq -e --arg id "$training_id" --arg name "Block 3 integrated workout" \
  '.id == $id and .training_name == $name' "$RUNNER_TEMP/block3-training-get.json" >/dev/null
echo "Training create and repeated read persisted in PostgreSQL"

plan_create="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-plan-created.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $token" \
  -d '{"name":"Block 3 plan","category":"Strength","durationMinutes":60}' \
  "$gateway_url/api/v1/plans")"
test "$plan_create" = "201"
plan_id="$(jq -er '.id' "$RUNNER_TEMP/block3-plan-created.json")"
plan_get_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-plan-get.json" -w '%{http_code}' \
  -H "Authorization: Bearer $token" \
  "$gateway_url/api/v1/plans/$plan_id")"
test "$plan_get_status" = "200"
jq -e --arg name "Block 3 plan" --arg id "$plan_id" \
  '.name == $name and ((.id | tostring) == $id)' "$RUNNER_TEMP/block3-plan-get.json" >/dev/null
echo "Training plan create and repeated read persisted in PostgreSQL"

post_create="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-post-created.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $token" \
  -d "{\"authorId\":\"attacker-controlled-id\",\"authorDisplayName\":\"Block 3\",\"text\":\"Integrated runtime evidence\",\"postType\":\"FREEFORM\",\"tags\":[\"block3\"],\"visibility\":\"PUBLIC\"}" \
  "$gateway_url/api/v1/posts")"
if [ "$post_create" != "201" ]; then
  echo "Recommendation post creation returned HTTP $post_create" >&2
  cat "$RUNNER_TEMP/block3-post-created.json" >&2
  exit 1
fi
post_id="$(jq -er '.id' "$RUNNER_TEMP/block3-post-created.json")"
post_get_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-post-get.json" -w '%{http_code}' \
  -H "Authorization: Bearer $token" \
  "$gateway_url/api/v1/posts/$post_id")"
test "$post_get_status" = "200"
jq -e --arg id "$post_id" --arg text "Integrated runtime evidence" --arg author "$user_id" \
  '.id == $id and .text == $text and .authorId == $author' "$RUNNER_TEMP/block3-post-get.json" >/dev/null
jq -e --arg author "$user_id" '.authorId == $author' "$RUNNER_TEMP/block3-post-created.json" >/dev/null
echo "PostController ignored a spoofed authorId and returned the authenticated author"

action_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-post-action.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $token" \
  -d '{"userId":"attacker-controlled-id","actionType":"LIKE"}' \
  "$gateway_url/api/v1/posts/$post_id/actions")"
test "$action_status" = "200"
jq -e --arg user "$user_id" --arg post "$post_id" \
  '.userId == $user and .postId == $post and .actionType == "LIKE"' \
  "$RUNNER_TEMP/block3-post-action.json" >/dev/null

history_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-post-history.json" -w '%{http_code}' \
  -H "Authorization: Bearer $token" "$gateway_url/api/v1/posts/history")"
test "$history_status" = "200"
jq -e --arg user "$user_id" --arg post "$post_id" \
  'type == "array" and any(.[]; .userId == $user and .postId == $post and .actionType == "LIKE")' \
  "$RUNNER_TEMP/block3-post-history.json" >/dev/null

other_username="block3_other_${suffix}"
other_password="$(openssl rand -hex 24)"
other_email="${other_username}@example.test"
other_register="$(curl -sS --fail --connect-timeout 3 --max-time 20 \
  -H 'Content-Type: application/json' \
  -d "{\"username\":\"$other_username\",\"email\":\"$other_email\",\"fullName\":\"Block 3 Other User\",\"password\":\"$other_password\"}" \
  "$gateway_url/api/v1/auth/register")"
other_token="$(printf '%s' "$other_register" | jq -er '.accessToken')"
other_user_id="$(printf '%s' "$other_register" | jq -er '.user.id')"
test "$other_user_id" != "$user_id"

other_history_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-other-history.json" -w '%{http_code}' \
  -H "Authorization: Bearer $other_token" "$gateway_url/api/v1/posts/history")"
test "$other_history_status" = "200"
jq -e 'type == "array" and length == 0' "$RUNNER_TEMP/block3-other-history.json" >/dev/null
echo "PostController action history is isolated to the authenticated user"

private_post_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-private-post-created.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $token" \
  -d '{"authorId":"attacker-controlled-id","authorDisplayName":"Block 3","text":"Private visibility acceptance fixture","postType":"FREEFORM","visibility":"PRIVATE"}' \
  "$gateway_url/api/v1/posts")"
test "$private_post_status" = "201"
private_post_id="$(jq -er '.id' "$RUNNER_TEMP/block3-private-post-created.json")"
jq -e --arg author "$user_id" '.authorId == $author' \
  "$RUNNER_TEMP/block3-private-post-created.json" >/dev/null

private_owner_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-private-owner.json" -w '%{http_code}' \
  -H "Authorization: Bearer $token" "$gateway_url/api/v1/posts/$private_post_id")"
test "$private_owner_status" = "200"
private_other_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-private-other.json" -w '%{http_code}' \
  -H "Authorization: Bearer $other_token" "$gateway_url/api/v1/posts/$private_post_id")"
test "$private_other_status" = "404"

delete_other_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o /dev/null -w '%{http_code}' -X DELETE \
  -H "Authorization: Bearer $other_token" "$gateway_url/api/v1/posts/$private_post_id")"
test "$delete_other_status" = "403"
private_owner_after_denied_delete="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o /dev/null -w '%{http_code}' \
  -H "Authorization: Bearer $token" "$gateway_url/api/v1/posts/$private_post_id")"
test "$private_owner_after_denied_delete" = "200"
delete_owner_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o /dev/null -w '%{http_code}' -X DELETE \
  -H "Authorization: Bearer $token" "$gateway_url/api/v1/posts/$private_post_id")"
test "$delete_owner_status" = "204"

private_deleted_status=200
for _ in $(seq 1 15); do
  private_deleted_status="$(curl -sS --connect-timeout 3 --max-time 20 \
    -o /dev/null -w '%{http_code}' \
    -H "Authorization: Bearer $token" "$gateway_url/api/v1/posts/$private_post_id" || true)"
  [ "$private_deleted_status" = "404" ] && break
  sleep 1
done
test "$private_deleted_status" = "404"
echo "PostController verified PRIVATE visibility, 403/204 delete ownership, and action/history identity"

search_status="$(curl -sS --connect-timeout 3 --max-time 30 \
  -o "$RUNNER_TEMP/block3-ai-search-fallback.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $token" \
  -d '{"query":"Integrated runtime evidence","userId":"attacker-controlled-id"}' \
  "$gateway_url/api/v1/search/search")"
test "$search_status" = "200"
jq -e '
  (.posts | type) == "array"
  and (.aiExplanation | type) == "string"
  and (.aiExplanation | contains("AI processing is disabled"))
' "$RUNNER_TEMP/block3-ai-search-fallback.json" >/dev/null
echo "Semantic search HTTP route succeeded with local fallback while external OpenAI processing was explicitly disabled"

feed_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-feed.json" -w '%{http_code}' \
  -H "Authorization: Bearer $token" \
  "$gateway_url/api/v1/feed/personalized?page=0&size=20")"
test "$feed_status" = "200"
jq -e '(.posts | type) == "array" and (.page | type) == "number"' \
  "$RUNNER_TEMP/block3-feed.json" >/dev/null
echo "Recommendation post persisted and personalized feed returned a valid response"

invalid_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-invalid.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $token" \
  -d '{"training_name":"","training_status":null}' \
  "$gateway_url/api/v1/trainings")"
test "$invalid_status" = "400"
jq -e 'type == "object"' "$RUNNER_TEMP/block3-invalid.json" >/dev/null
echo "Downstream validation returned controlled HTTP 400 without unexpected 500"

"${compose[@]}" kill -s SIGKILL trains-service
sleep 2
trains_failure_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o /dev/null -w '%{http_code}' \
  -H "Authorization: Bearer $token" \
  "$gateway_url/api/v1/plans" || true)"
test "$trains_failure_status" != "200"
"${compose[@]}" up -d --wait --wait-timeout 180 trains-service
for _ in $(seq 1 45); do
  if [ "$(curl -sS --connect-timeout 3 --max-time 20 -o /dev/null -w '%{http_code}' \
    -H "Authorization: Bearer $token" "$gateway_url/api/v1/plans" || true)" = "200" ]; then
    echo "Trains-Service failure and recovery returned to HTTP 200"
    break
  fi
  sleep 2
done
test "$(curl -sS --connect-timeout 3 --max-time 20 -o /dev/null -w '%{http_code}' \
  -H "Authorization: Bearer $token" "$gateway_url/api/v1/plans" || true)" = "200"

frontend_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/block3-frontend.html" -w '%{http_code}' "$frontend_url/")"
test "$frontend_status" = "200"
frontend_proxy_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o /dev/null -w '%{http_code}' \
  -H "Authorization: Bearer $token" \
  "$frontend_url/api/v1/plans")"
test "$frontend_proxy_status" = "200"
grep -qi '<div id="root"' "$RUNNER_TEMP/block3-frontend.html"
echo "Frontend served static content and proxied an authenticated API request through Gateway"

"${compose[@]}" exec -T kafka /opt/kafka/bin/kafka-console-consumer.sh \
  --bootstrap-server localhost:9092 --topic training.created \
  --from-beginning --timeout-ms 30000 2>/dev/null |
  grep -F "$training_id" >/dev/null
for _ in $(seq 1 30); do
  if "${compose[@]}" logs --no-color training-service 2>/dev/null |
    grep -F "Received TrainingCreatedEvent" >/dev/null; then
    echo "Kafka training.created event reached the real Training-Service consumer"
    break
  fi
  sleep 2
done
"${compose[@]}" logs --no-color training-service 2>/dev/null |
  grep -F "Received TrainingCreatedEvent" >/dev/null

printf '{"trainingId":"%s","userId":"%s","trainingDate":"%s","trainingName":"Block 3 integrated workout"}' \
  "$training_id" "$user_id" "$training_date" |
  "${compose[@]}" exec -T kafka \
    /opt/kafka/bin/kafka-console-producer.sh \
      --bootstrap-server localhost:9092 --topic training.created

for _ in $(seq 1 30); do
  delivered_count="$("${compose[@]}" logs --no-color training-service 2>/dev/null |
    grep -F "Received TrainingCreatedEvent" |
    grep -F "$training_id" |
    wc -l | tr -d ' ')"
  if [ "${delivered_count:-0}" -ge 2 ]; then
    echo "Kafka training.created repeat delivery reached the real Training-Service consumer"
    break
  fi
  sleep 2
done
test "${delivered_count:-0}" -ge 2
