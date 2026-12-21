"! <p class="shorttext synchronized" lang="EN">Application job: migrates a run</p>
"! Takes the key of a migration run and posts its cheques. The job is scheduled
"! by the action Migrate of the application, never by hand: a run that is not
"! waiting for its migration is refused.
"! <br>
"! Implements the job interfaces that exist since the minimum release;
"! IF_APJ_RT_RUN is newer.
CLASS zcl_boe_migration_job DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_apj_dt_exec_object.
    INTERFACES if_apj_rt_exec_object.

  PRIVATE SECTION.
    "! Length of the key of a run as text.
    CONSTANTS uuid_length TYPE i VALUE 32.

ENDCLASS.



CLASS zcl_boe_migration_job IMPLEMENTATION.

  METHOD if_apj_dt_exec_object~get_parameters.
    et_parameter_def = VALUE #( ( selname        = zif_boe_job_scheduler=>run_parameter
                                  kind           = if_apj_dt_exec_object=>parameter
                                  datatype       = 'C'
                                  length         = uuid_length
                                  param_text     = 'Migration run'
                                  changeable_ind = abap_true ) ).
  ENDMETHOD.

  METHOD if_apj_rt_exec_object~execute.
    DATA run_key TYPE c LENGTH uuid_length.
    DATA run_uuid TYPE sysuuid_x16.
    DATA store TYPE REF TO zif_boe_migration_store.
    DATA processor TYPE REF TO zif_boe_migration_processor.

    " without the parameter the key stays initial, and the store refuses the run
    run_key  = VALUE #( it_parameters[ selname = zif_boe_job_scheduler=>run_parameter ]-low OPTIONAL ).
    run_uuid = run_key.

    store     = NEW zcl_boe_migration_store( ).
    processor = NEW zcl_boe_migration_processor( NEW zcl_boe_posting_provider( ) ).

    TRY.
        DATA(batch) = store->start( run_uuid ).
        processor->process( batch    = batch
                            listener = store ).
        store->finish( ).
      CATCH zcx_boe_migration INTO DATA(error).
        RAISE EXCEPTION NEW cx_apj_rt_content( previous = error ).
    ENDTRY.
  ENDMETHOD.

ENDCLASS.
