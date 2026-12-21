"! <p class="shorttext synchronized" lang="EN">Background job that migrates a run</p>
"! Schedules an application job from the job template ZBOE_MIGRATION.
CLASS zcl_boe_job_scheduler DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES zif_boe_job_scheduler.

  PRIVATE SECTION.
    CONSTANTS job_template TYPE cl_apj_rt_api=>ty_template_name VALUE 'ZBOE_MIGRATION'.
    CONSTANTS job_text TYPE cl_apj_rt_api=>ty_job_text VALUE 'Bill of exchange: migration run'.

    CONSTANTS:
      "! Job statuses after which a job does nothing any more.
      BEGIN OF ended,
        finished TYPE cl_apj_rt_api=>ty_job_status VALUE 'F',
        aborted  TYPE cl_apj_rt_api=>ty_job_status VALUE 'A',
      END OF ended.

    CONSTANTS:
      "! Message of the job framework about a job that it does not know.
      BEGIN OF job_unknown,
        id     TYPE symsgid VALUE 'APJ_RT',
        number TYPE symsgno VALUE '003',
      END OF job_unknown.

ENDCLASS.



CLASS zcl_boe_job_scheduler IMPLEMENTATION.

  METHOD zif_boe_job_scheduler~schedule.
    " start_immediately is no option: it commits, which ends in a runtime error in the
    " save sequence of a business object. A start time that has passed starts the job at once
    GET TIME STAMP FIELD DATA(now).

    TRY.
        cl_apj_rt_api=>schedule_job(
          EXPORTING
            iv_job_template_name   = job_template
            iv_job_text            = job_text
            is_start_info          = VALUE #( timestamp = now )
            it_job_parameter_value = VALUE #( ( name    = zif_boe_job_scheduler=>run_parameter
                                                t_value = VALUE #( ( sign   = 'I'
                                                                     option = 'EQ'
                                                                     low    = |{ run_uuid }| ) ) ) )
          IMPORTING
            ev_jobname             = DATA(job_name)
            ev_jobcount            = DATA(job_number) ).
      CATCH cx_apj_rt INTO DATA(rejected).
        RAISE EXCEPTION TYPE zcx_boe_migration
          MESSAGE e083(zboe)
          EXPORTING
            previous = rejected.
    ENDTRY.

    result = VALUE #( name   = job_name
                      number = job_number ).
  ENDMETHOD.

  METHOD zif_boe_job_scheduler~is_active.
    TRY.
        cl_apj_rt_api=>get_job_status(
          EXPORTING
            iv_jobname    = CONV #( job-name )
            iv_jobcount   = CONV #( job-number )
          IMPORTING
            ev_job_status = DATA(status) ).
        result = xsdbool( status <> ended-finished AND status <> ended-aborted ).
      CATCH cx_apj_rt INTO DATA(error).
        " any other failure leaves open whether the job runs - it then counts as active,
        " because a second job must not start next to it
        result = xsdbool(    error->if_t100_message~t100key-msgid <> job_unknown-id
                          OR error->if_t100_message~t100key-msgno <> job_unknown-number ).
    ENDTRY.
  ENDMETHOD.

ENDCLASS.
