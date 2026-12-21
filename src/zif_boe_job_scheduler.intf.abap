"! <p class="shorttext synchronized" lang="EN">Background job that migrates a run</p>
"! Keeps the job scheduling of the system away from the business object.
INTERFACE zif_boe_job_scheduler
  PUBLIC.

  "! Parameter of the job that takes the key of the run.
  CONSTANTS run_parameter TYPE c LENGTH 8 VALUE 'RUNUUID'.

  TYPES:
    "! What identifies a job in the system.
    BEGIN OF job,
      name   TYPE zboe_job_name,
      number TYPE zboe_job_count,
    END OF job.

  "! Schedules the job for a run, to start as soon as the caller has committed.
  "! Writes to the database and does not commit: inside a RAP business object
  "! it is called from the save sequence only.
  "!
  "! @parameter run_uuid          | The run
  "! @parameter result            | The job
  "! @raising   zcx_boe_migration | The system did not accept the job
  METHODS schedule
    IMPORTING run_uuid      TYPE sysuuid_x16
    RETURNING VALUE(result) TYPE job
    RAISING   zcx_boe_migration.

  "! Tells whether a job is still waiting or running.
  "!
  "! @parameter job    | The job
  "! @parameter result | abap_false when the job has ended or no longer exists
  METHODS is_active
    IMPORTING job           TYPE job
    RETURNING VALUE(result) TYPE abap_bool.

ENDINTERFACE.
