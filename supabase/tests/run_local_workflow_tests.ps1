$ErrorActionPreference = 'Stop'
$container = 'queueease-workflow-tests'
$image = 'public.ecr.aws/supabase/postgres:17.12.0.002'
$dockerEngineReady = $false
$containerCreated = $false
$migrationFiles = @(
  '20261115163846_queueease_initial_schema_20261115154936.sql',
  '20261115174955_queueease_phase_b_user_operations_20261116013759.sql',
  '20261116011513_queueease_admin_operations_20261116085254.sql',
  '20261203051316_queueease_patient_booking_calendar_20261202120000.sql',
  '20261203051332_queueease_checkin_manila_time_20261202130000.sql',
  '20261203051422_queueease_department_checkin_workflows_20261203100000.sql',
  '20261203051451_queueease_portal_read_operations_20261203110000.sql',
  '20261203051541_queueease_patient_live_queue_20261203120000.sql',
  '20261203051603_queueease_training_catalog_descriptions_20261203130000.sql',
  '20261203051628_queueease_admin_queue_snapshot_activity_20261203140000.sql',
  '20261203051652_queueease_snapshot_scope_corrections_20261203150000.sql',
  '20261203051717_queueease_staff_account_management_20261203160000.sql',
  '20261203051757_queueease_patient_appointment_history_20261203170000.sql',
  '20261203154136_queueease_revoke_legacy_staff_role_rpc.sql',
  '20261203180000_queueease_admin_staff_invitation_workflow.sql',
  '20261204060410_queueease_admin_hospital_queue_snapshot.sql',
  '20261204100000_queueease_admin_staff_inventory_filter_forward.sql'
)

try {
  try { docker info 2>$null | Out-Null } catch { }
  if ($LASTEXITCODE -ne 0) { throw 'Docker Desktop Linux engine is not running; start it before running the isolated SQL workflow tests.' }
  $dockerEngineReady = $true
  $existingContainer = @(docker ps --all --quiet --filter "name=^/$container`$")
  if ($LASTEXITCODE -ne 0) { throw 'Could not safely inspect local Docker containers.' }
  if ($existingContainer.Count -gt 0) { throw "Refusing to replace existing container '$container'; inspect/remove it manually only after confirming it contains no data to preserve." }
  docker run --name $container --network none --platform linux/amd64 -e POSTGRES_PASSWORD=queueease-local-only -d $image | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'Could not create the isolated workflow-test container.' }
  $containerCreated = $true
  $ready = $false
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    $health = docker inspect --format '{{.State.Health.Status}}' $container 2>$null
    if ($LASTEXITCODE -eq 0 -and $health.Trim() -eq 'healthy') { $ready = $true; break }
    Start-Sleep -Seconds 1
  }
  if (-not $ready) { throw 'Isolated local PostgreSQL did not become ready.' }
  docker exec $container psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -q -c "do `$`$ begin if not exists(select 1 from pg_roles where rolname='postgres') then create role postgres superuser login; end if; end `$`$;"
  if ($LASTEXITCODE -ne 0) { throw 'Could not create the local postgres migration role.' }

  foreach ($file in $migrationFiles) {
    if ($file -eq '20261203180000_queueease_admin_staff_invitation_workflow.sql') {
      # This test image lacks two helpers present in the hosted Supabase Auth
      # schema. Keep the compatibility definitions isolated to this container.
      Get-Content -Raw 'supabase/tests/local_supabase_auth_compatibility.sql' |
        docker exec -i $container psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -q
      if ($LASTEXITCODE -ne 0) { throw 'Could not prepare the isolated Auth confirmation-column compatibility shim.' }
    }
    if ($file -eq '20261203051422_queueease_department_checkin_workflows_20261203100000.sql') {
      Get-Content -Raw 'supabase/tests/legacy_general_history_seed.sql' |
        docker exec -i $container psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q
      if ($LASTEXITCODE -ne 0) { throw 'Legacy General history fixture seed failed.' }
      Write-Output 'PASS seeded legacy General history before department migration'
    }
    Get-Content -Raw (Join-Path 'supabase/migrations' $file) |
      docker exec -i $container psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q
    if ($LASTEXITCODE -ne 0) { throw "Migration failed: $file" }
    Write-Output "PASS migration $file"
  }

  Get-Content -Raw 'supabase/tests/admin_set_staff_role_revocation_assertion.sql' |
    docker exec -i $container psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q
  if ($LASTEXITCODE -ne 0) { throw 'Legacy staff-role RPC grant revocation assertion failed.' }
  Write-Output 'PASS legacy staff-role RPC is retained but not executable by API roles or PUBLIC; dedicated deactivation grant remains'

  Get-Content -Raw 'supabase/tests/rpc_signature_assertions.sql' |
    docker exec -i $container psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q
  if ($LASTEXITCODE -ne 0) { throw 'Frontend RPC signature or grant assertions failed.' }
  Write-Output 'PASS frontend RPC signatures and public/private snapshot grants'

  docker exec $container psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -q -c 'alter table auth.users add column if not exists is_anonymous boolean not null default false'
  if ($LASTEXITCODE -ne 0) { throw 'Could not prepare the auth.users local-image compatibility shim.' }
  Get-Content -Raw 'supabase/tests/department_workflows_setup.sql' |
    docker exec -i $container psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q
  if ($LASTEXITCODE -ne 0) { throw 'Workflow test fixture setup failed.' }

  $raceInvitation = docker exec $container psql -U postgres -d postgres -Atqc "select id from public.staff_invitation_requests where email='simultaneous-race-staff@test.invalid'"
  if ($LASTEXITCODE -ne 0 -or $raceInvitation.Trim() -notmatch '^[0-9a-f-]{36}$') { throw 'Concurrent invitation race fixture was not created.' }
  $invitationRaceCall = {
    param($ContainerName, $InvitationId, $Operation)
    if ($Operation -eq 'claim') {
      $sql = "begin; select pg_sleep(0.25); select set_config('request.jwt.claims','{`"role`":`"service_role`"}',true); select public.admin_claim_staff_invitation('$InvitationId'::uuid,'00000000-0000-4000-8000-000000000001'); commit;"
    } else {
      $sql = "begin; select pg_sleep(0.25); select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true); select set_config('request.jwt.claims','{`"role`":`"authenticated`",`"sub`":`"00000000-0000-4000-8000-000000000001`"}',true); select public.admin_cancel_staff_invitation('$InvitationId'::uuid); commit;"
    }
    $result = & docker exec $ContainerName psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q -t -c $sql 2>&1
    [pscustomobject]@{ Operation = $Operation; ExitCode = $LASTEXITCODE; Output = ($result -join "`n") }
  }
  $claimRaceJob = Start-Job -ScriptBlock $invitationRaceCall -ArgumentList $container,$raceInvitation.Trim(),'claim'
  $cancelRaceJob = Start-Job -ScriptBlock $invitationRaceCall -ArgumentList $container,$raceInvitation.Trim(),'cancel'
  Wait-Job $claimRaceJob,$cancelRaceJob | Out-Null
  $claimRaceResult = Receive-Job $claimRaceJob
  $cancelRaceResult = Receive-Job $cancelRaceJob
  Remove-Job $claimRaceJob,$cancelRaceJob
  $raceResults = @($claimRaceResult,$cancelRaceResult)
  $raceSuccesses = @($raceResults | Where-Object { [int]$_.ExitCode -eq 0 }).Count
  $raceRejections = @($raceResults | Where-Object { [int]$_.ExitCode -ne 0 }).Count
  if ($raceSuccesses -ne 1 -or $raceRejections -ne 1) {
    throw "Concurrent invitation claim/cancel expected one winner and one rejected operation; got $raceSuccesses successes and $raceRejections rejections. $($raceResults.Output -join '; ')"
  }
  $raceState = docker exec $container psql -U postgres -d postgres -Atqc "select case when (status='sending' and claim_token is not null and auth_user_id is null) or (status='cancelled' and claim_token is null and auth_user_id is null) then 'valid' else 'invalid' end from public.staff_invitation_requests where id='$($raceInvitation.Trim())'::uuid"
  if ($LASTEXITCODE -ne 0 -or $raceState.Trim() -ne 'valid') { throw "Concurrent invitation claim/cancel left an invalid state: $($raceState.Trim())" }
  Write-Output "PASS concurrent PostgreSQL invitation claim/cancel race (winner=$(@($raceResults | Where-Object { [int]$_.ExitCode -eq 0 })[0].Operation); final state valid)"

  Get-Content -Raw 'supabase/tests/department_workflows_assertions.sql' |
    docker exec -i $container psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q
  if ($LASTEXITCODE -ne 0) { throw 'Workflow behavioral assertions failed.' }
  Write-Output 'PASS workflow behavioral assertions'

  $trainingSeed = "select set_config('queueease.allow_training_seed','on',false);`n" + (Get-Content -Raw 'supabase/tests/training_sample_seed.sql')
  $trainingSeed | docker exec -i $container psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q
  if ($LASTEXITCODE -ne 0) { throw 'Local TRAINING / SAMPLE data seed failed.' }
  $trainingSeed | docker exec -i $container psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q
  if ($LASTEXITCODE -ne 0) { throw 'Re-running the local TRAINING / SAMPLE seed failed.' }
  Get-Content -Raw 'supabase/tests/training_sample_assertions.sql' |
    docker exec -i $container psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q
  if ($LASTEXITCODE -ne 0) { throw 'TRAINING / SAMPLE behavior assertions failed.' }
  Write-Output 'PASS guarded idempotent TRAINING / SAMPLE catalog, schedules, appointments, queues and owner-specific live tracking'

  $call = {
    param($ContainerName, $UserId)
    $sql = "begin; select set_config('request.jwt.claim.sub','$UserId',true); select public.book_department_appointment(901,901,(select id from public.schedules where department_id=901 and time_slot='12:00'),'Concurrent capacity test',''); commit;"
    $result = & docker exec $ContainerName psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q -t -c $sql 2>&1
    [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($result -join "`n") }
  }
  $jobA = Start-Job -ScriptBlock $call -ArgumentList $container,'00000000-0000-4000-8000-000000000002'
  $jobB = Start-Job -ScriptBlock $call -ArgumentList $container,'00000000-0000-4000-8000-000000000003'
  Wait-Job $jobA,$jobB | Out-Null
  $resultA = Receive-Job $jobA
  $resultB = Receive-Job $jobB
  $race = @($resultA) + @($resultB)
  Remove-Job $jobA,$jobB
  $successes = @($race | Where-Object { [int]$_.ExitCode -eq 0 }).Count
  $failures = @($race | Where-Object { [int]$_.ExitCode -ne 0 }).Count
  if ($successes -ne 1 -or $failures -ne 1) { throw "Concurrent capacity test expected 1 success/1 rejection; got $successes/$failures. $($race.Output -join '; ')" }
  $booked = docker exec $container psql -U postgres -d postgres -Atqc "select count(*) from public.appointments a join public.schedules s on s.id=a.schedule_id where s.department_id=901 and s.time_slot='12:00' and a.status in ('Pending','Confirmed')"
  if ($booked.Trim() -ne '1') { throw "Concurrent capacity test left $($booked.Trim()) active bookings." }
  Write-Output 'PASS concurrent booking capacity (one succeeds, one rejected)'

  $security = docker exec $container psql -U postgres -d postgres -Atqc "select p.proname||':'||coalesce(array_to_string(p.proconfig,','),'')||':'||r.rolname from pg_proc p join pg_namespace n on n.oid=p.pronamespace join pg_roles r on r.oid=p.proowner where n.nspname='public' and p.prosecdef and p.proname in ('get_booking_calendar','admin_decide_appointment','admin_set_checkin_enabled','admin_verify_patient_priority','admin_set_priority_proof_policy','staff_check_in_appointment','staff_register_walkin','public_department_queue_snapshot','admin_portal_snapshot','admin_hospital_queue_snapshot','book_department_appointment','staff_advance_department_queue','staff_set_department_queue_status','admin_upsert_department_schedule','admin_assign_department_staff','admin_set_staff_role','admin_set_staff_account_active','admin_staff_accounts','patient_appointment_history','admin_upsert_department','admin_upsert_service','admin_claim_staff_invitation','admin_release_staff_invitation_claim','handle_queueease_auth_user_created','handle_queueease_staff_invitation_acceptance') order by p.proname"
  $securityLines = @($security -split "`r?`n" | Where-Object { $_ })
  if ($securityLines.Count -ne 25 -or @($securityLines | Where-Object { $_ -notmatch 'search_path=' -or $_ -notmatch ':postgres$' }).Count -gt 0) {
    throw "SECURITY DEFINER owner/search_path audit failed. Rows: $($securityLines -join '; ')"
  }
  Write-Output 'PASS SECURITY DEFINER owner/search_path audit'
  $securityDefects = docker exec $container psql -U postgres -d postgres -Atqc "select n.nspname||'.'||p.proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace join pg_roles r on r.oid=p.proowner where n.nspname in ('public','private') and p.prosecdef and (r.rolname<>'postgres' or not exists(select 1 from unnest(coalesce(p.proconfig,array[]::text[])) c where c like 'search_path=%') or exists(select 1 from aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a where a.grantee=0 and a.privilege_type='EXECUTE')) order by 1"
  if (@($securityDefects -split "`r?`n" | Where-Object { $_ }).Count -gt 0) { throw "Legacy SECURITY DEFINER audit failed: $($securityDefects -join '; ')" }
  Write-Output 'PASS all public/private SECURITY DEFINER owner, search_path and PUBLIC EXECUTE audit'
}
finally {
  if ($dockerEngineReady -and $containerCreated) { docker rm -f $container 2>$null | Out-Null }
}



