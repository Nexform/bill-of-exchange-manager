*"* use this source file for your ABAP unit test classes

"! <p class="shorttext" lang="EN">CDS and draft table doubles for the tests of the run</p>
"! READ ENTITIES is served through the CDS entities, so every entity of the
"! business object is doubled with its base dependencies, which doubles its
"! table as well. The draft tables are declared in the behavior definition and
"! need doubles of their own.
CLASS lth_run_doubles DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    TYPES runs TYPE STANDARD TABLE OF ztboe_run WITH EMPTY KEY.
    TYPES cheques TYPE STANDARD TABLE OF ztboe_item WITH EMPTY KEY.
    TYPES messages TYPE STANDARD TABLE OF ztboe_msg WITH EMPTY KEY.

    "! Creates both doubles once; further calls do nothing.
    CLASS-METHODS create.
    "! Destroys both doubles.
    CLASS-METHODS destroy.
    "! Empties both doubles - called in every setup.
    CLASS-METHODS clear.
    "! Puts saved data into the doubled tables.
    "!
    "! @parameter runs     | Runs
    "! @parameter cheques  | Their cheques
    "! @parameter messages | Messages about the cheques
    CLASS-METHODS given
      IMPORTING runs     TYPE runs
                cheques  TYPE cheques
                messages TYPE messages OPTIONAL.

  PRIVATE SECTION.
    CLASS-DATA cds_environment   TYPE REF TO if_cds_test_environment.
    CLASS-DATA draft_environment TYPE REF TO if_osql_test_environment.
ENDCLASS.


CLASS lth_run_doubles IMPLEMENTATION.
  METHOD create.
    IF cds_environment IS BOUND.
      RETURN.
    ENDIF.

    cds_environment = cl_cds_test_environment=>create_for_multiple_cds(
                          i_for_entities = VALUE #( ( i_for_entity               = 'ZR_BOEMIGRATIONRUN'
                                                      i_select_base_dependencies = abap_true )
                                                    ( i_for_entity               = 'ZR_BOEMIGRATIONITEM'
                                                      i_select_base_dependencies = abap_true )
                                                    ( i_for_entity               = 'ZR_BOEMIGRATIONMESSAGE'
                                                      i_select_base_dependencies = abap_true ) ) ).

    draft_environment = cl_osql_test_environment=>create( VALUE #( ( 'ZTBOE_RUN_D' )
                                                                   ( 'ZTBOE_ITEM_D' )
                                                                   ( 'ZTBOE_MSG_D' ) ) ).
  ENDMETHOD.

  METHOD destroy.
    IF cds_environment IS NOT BOUND.
      RETURN.
    ENDIF.

    cds_environment->destroy( ).
    draft_environment->destroy( ).
    CLEAR cds_environment.
    CLEAR draft_environment.
  ENDMETHOD.

  METHOD clear.
    cds_environment->clear_doubles( ).
    draft_environment->clear_doubles( ).
  ENDMETHOD.

  METHOD given.
    cds_environment->insert_test_data( runs ).

    IF cheques IS NOT INITIAL.
      cds_environment->insert_test_data( cheques ).
    ENDIF.

    IF messages IS NOT INITIAL.
      cds_environment->insert_test_data( messages ).
    ENDIF.
  ENDMETHOD.
ENDCLASS.


"! <p class="shorttext" lang="EN">Master data with one company code</p>
"! The checks of the run header ask only for company codes; the other
"! questions of the interface stay unanswered.
CLASS ltd_master_data DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_boe_master_data.

    "! The one company code that exists.
    CONSTANTS existing_company_code TYPE zboe_company_code VALUE 'GR01'.
ENDCLASS.


CLASS ltd_master_data IMPLEMENTATION.
  METHOD zif_boe_master_data~existing_company_codes.
    IF line_exists( company_codes[ company_code = existing_company_code ] ).
      result = VALUE #( ( company_code = existing_company_code ) ).
    ENDIF.
  ENDMETHOD.

  METHOD zif_boe_master_data~customers_in_company ##NEEDED.
  ENDMETHOD.

  METHOD zif_boe_master_data~currencies ##NEEDED.
  ENDMETHOD.

  METHOD zif_boe_master_data~existing_banks ##NEEDED.
  ENDMETHOD.

  METHOD zif_boe_master_data~house_bank_accounts ##NEEDED.
  ENDMETHOD.
ENDCLASS.


"! <p class="shorttext" lang="EN">A file check that returns the outcome it was given</p>
CLASS ltd_run_check DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_boe_run_check.

    "! Cheques and messages the check returns.
    DATA outcome TYPE zif_boe_migration=>check_result.
    "! abap_true: the file counts as unusable.
    DATA rejects_file TYPE abap_bool.
ENDCLASS.


CLASS ltd_run_check IMPLEMENTATION.
  METHOD zif_boe_run_check~check.
    IF rejects_file = abap_true.
      RAISE EXCEPTION NEW zcx_boe_file( ).
    ENDIF.

    result = outcome.
  ENDMETHOD.
ENDCLASS.


"! <p class="shorttext" lang="EN">Job scheduling that only takes notes</p>
CLASS ltd_job_scheduler DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    TYPES run_keys TYPE STANDARD TABLE OF sysuuid_x16 WITH EMPTY KEY.

    INTERFACES zif_boe_job_scheduler.

    CONSTANTS job_name TYPE zboe_job_name VALUE 'JOB1'.

    "! Runs a job was scheduled for.
    DATA scheduled_runs TYPE run_keys.
    "! Whether the job of a run counts as waiting or running.
    DATA has_active_job TYPE abap_bool.
ENDCLASS.


CLASS ltd_job_scheduler IMPLEMENTATION.
  METHOD zif_boe_job_scheduler~schedule.
    INSERT run_uuid INTO TABLE scheduled_runs.
    result = VALUE #( name   = job_name
                      number = '00000001' ).
  ENDMETHOD.

  METHOD zif_boe_job_scheduler~is_active.
    result = has_active_job.
  ENDMETHOD.
ENDCLASS.


"! <p class="shorttext" lang="EN">The run through EML: initial status and header checks</p>
"! Drives the business object the way a consumer does, so that the wiring of
"! the behavior definition is tested together with the handler.
"! @testing BDEF:ZR_BoEMigrationRun
CLASS ltc_run DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    TYPES failed_late   TYPE RESPONSE FOR FAILED   LATE zr_boemigrationrun.
    TYPES reported_late TYPE RESPONSE FOR REPORTED LATE zr_boemigrationrun.

    "! Message numbers of ZBOE that the header checks report.
    CONSTANTS:
      BEGIN OF message,
        company_code_missing TYPE symsgno VALUE '030',
        posting_date_missing TYPE symsgno VALUE '031',
        description_missing  TYPE symsgno VALUE '032',
        company_code_unknown TYPE symsgno VALUE '033',
      END OF message.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.
    METHODS teardown.

    "! Creates a run and takes it through the save sequence.
    "! Every parameter defaults to a valid value, so a test names only what it
    "! wants to be wrong.
    "!
    "! @parameter description  | Description of the run
    "! @parameter company_code | Company code of the run
    "! @parameter posting_date | Posting date of the run
    "! @parameter failed       | Runs the save sequence rejected
    "! @parameter reported     | Messages of the save sequence
    METHODS create_and_save
      IMPORTING description  TYPE zboe_description DEFAULT 'Cutover'
                company_code TYPE zboe_company_code DEFAULT ltd_master_data=>existing_company_code
                posting_date TYPE zboe_posting_date DEFAULT '20261231'
      EXPORTING failed       TYPE failed_late
                reported     TYPE reported_late.

    "! Asserts that the save sequence reported a message of ZBOE.
    "!
    "! @parameter reported | Messages of the save sequence
    "! @parameter expected | Message number that has to be among them
    METHODS assert_message
      IMPORTING reported TYPE reported_late
                expected TYPE symsgno.

    METHODS given_valid_run_then_saved     FOR TESTING.
    METHODS given_no_descr_then_rejected   FOR TESTING.
    METHODS given_no_company_then_rejected FOR TESTING.
    METHODS given_unknown_company_then_rej FOR TESTING.
    METHODS given_no_date_then_rejected    FOR TESTING.
    METHODS when_created_then_status_open  FOR TESTING.

ENDCLASS.


"! <p class="shorttext" lang="EN">The check of the migration file through EML</p>
"! The check itself is a double: the tests are about what the business object
"! does with its outcome.
"! @testing BDEF:ZR_BoEMigrationRun
CLASS ltc_file_check DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    TYPES run_key TYPE STRUCTURE FOR READ IMPORT zr_boemigrationrun\\run.
    TYPES cheque_list TYPE TABLE FOR READ RESULT zr_boemigrationrun\\run\_items.

    DATA run_check TYPE REF TO ltd_run_check.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    "! A check that finds two cheques in the file, the second with an error.
    METHODS setup.
    METHODS teardown.

    "! Creates a run with a file, in the transactional buffer.
    "!
    "! @parameter result | Key of the run
    METHODS run_with_file
      RETURNING VALUE(result) TYPE run_key.

    "! Executes the check of the file.
    "!
    "! @parameter run    | Key of the run
    "! @parameter result | abap_true when the action was rejected
    METHODS check_file
      IMPORTING run           TYPE run_key
      RETURNING VALUE(result) TYPE abap_bool.

    METHODS cheques_of
      IMPORTING run           TYPE run_key
      RETURNING VALUE(result) TYPE cheque_list.

    METHODS given_file_then_cheques_stored FOR TESTING.
    METHODS given_error_then_message_kept  FOR TESTING.
    METHODS given_file_then_counted        FOR TESTING.
    METHODS given_unusable_file_then_fails FOR TESTING.
    METHODS when_checked_twice_then_once   FOR TESTING.
    METHODS when_file_changes_then_no_cheq FOR TESTING.

ENDCLASS.


"! <p class="shorttext" lang="EN">The migration of a run through EML</p>
"! The request of the user, the steps of the background job and what a run
"! allows in between. The job itself is a double.
"! @testing BDEF:ZR_BoEMigrationRun
CLASS ltc_migration DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    TYPES cheque_statuses TYPE STANDARD TABLE OF zboe_item_status WITH EMPTY KEY.

    CONSTANTS run_uuid TYPE sysuuid_x16 VALUE '000000000000000000000000000000A0'.
    CONSTANTS cheque_uuid TYPE sysuuid_x16 VALUE '000000000000000000000000000000A1'.

    DATA job_scheduler TYPE REF TO ltd_job_scheduler.
    "! A saved run whose file was checked; a test changes what it is about.
    DATA run TYPE ztboe_run.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.
    METHODS teardown.

    "! Puts the run into the doubles, with one cheque per status.
    "!
    "! @parameter statuses | Statuses of the cheques
    METHODS given_run
      IMPORTING statuses TYPE cheque_statuses OPTIONAL.

    "! Asks for the migration of the run.
    "!
    "! @parameter result | abap_true when the action was rejected
    METHODS migrate
      RETURNING VALUE(result) TYPE abap_bool.

    "! Finishes the processing of a run whose cheques have ended in these statuses.
    "!
    "! @parameter statuses | Statuses of the cheques
    "! @parameter result   | Status of the run after that
    METHODS status_after
      IMPORTING statuses      TYPE cheque_statuses
      RETURNING VALUE(result) TYPE zboe_run_status.

    METHODS run_status
      RETURNING VALUE(result) TYPE zboe_run_status.

    METHODS given_checked_file_then_queued FOR TESTING.
    METHODS given_file_error_then_rejected FOR TESTING.
    METHODS given_no_cheque_then_rejected  FOR TESTING.
    METHODS given_completed_then_rejected  FOR TESTING.
    METHODS given_active_job_then_rejected FOR TESTING.
    METHODS given_lost_job_then_queued     FOR TESTING.
    METHODS when_saved_then_job_scheduled  FOR TESTING.
    METHODS given_documents_then_no_change FOR TESTING.
    METHODS given_queued_then_started      FOR TESTING.
    METHODS given_started_then_not_again   FOR TESTING.
    METHODS given_all_migrated_then_done   FOR TESTING.
    METHODS given_some_failed_then_errors  FOR TESTING.
    METHODS given_none_migrated_then_open  FOR TESTING.
    METHODS given_doubt_then_not_open      FOR TESTING.
    METHODS given_result_then_on_cheque    FOR TESTING.
    METHODS given_result_then_old_msg_gone FOR TESTING.

ENDCLASS.


CLASS ltc_run IMPLEMENTATION.

  METHOD class_setup.
    lth_run_doubles=>create( ).
  ENDMETHOD.

  METHOD class_teardown.
    lth_run_doubles=>destroy( ).
  ENDMETHOD.

  METHOD setup.
    lth_run_doubles=>clear( ).
    lcl_run_factory=>inject_master_data( NEW ltd_master_data( ) ).
  ENDMETHOD.

  METHOD teardown.
    ROLLBACK ENTITIES.
    lcl_run_factory=>inject_master_data( VALUE #( ) ).
  ENDMETHOD.

  METHOD create_and_save.
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           CREATE FIELDS ( description companycode postingdate )
           WITH VALUE #( ( %cid        = 'RUN1'
                           description = description
                           companycode = company_code
                           postingdate = posting_date ) ).

    COMMIT ENTITIES RESPONSE OF zr_boemigrationrun
           FAILED   DATA(commit_failed)
           REPORTED DATA(commit_reported).

    failed   = commit_failed.
    reported = commit_reported.
  ENDMETHOD.

  METHOD assert_message.
    DATA(found) = abap_false.

    LOOP AT reported-run INTO DATA(entry).
      " entries that only clear a state area carry no message object
      IF entry-%msg IS BOUND AND entry-%msg->if_t100_message~t100key-msgno = expected.
        found = abap_true.
        EXIT.
      ENDIF.
    ENDLOOP.

    cl_abap_unit_assert=>assert_true( act = found
                                      msg = |Message { expected } of ZBOE was not reported on save| ).
  ENDMETHOD.

  METHOD given_valid_run_then_saved.
    " ACT
    create_and_save( IMPORTING failed = DATA(failed) ).

    " ASSERT
    cl_abap_unit_assert=>assert_initial( act = failed-run
                                         msg = `A run with company code and posting date must be saved` ).
  ENDMETHOD.

  METHOD given_no_descr_then_rejected.
    " ACT
    create_and_save( EXPORTING description = VALUE #( )
                     IMPORTING failed      = DATA(failed)
                               reported    = DATA(reported) ).

    " ASSERT
    cl_abap_unit_assert=>assert_not_initial( act = failed-run
                                             msg = `A run without a description must be rejected` ).
    assert_message( reported = reported
                    expected = message-description_missing ).
  ENDMETHOD.

  METHOD given_no_company_then_rejected.
    " ACT
    create_and_save( EXPORTING company_code = VALUE #( )
                     IMPORTING failed       = DATA(failed)
                               reported     = DATA(reported) ).

    " ASSERT
    cl_abap_unit_assert=>assert_not_initial( act = failed-run
                                             msg = `A run without a company code must be rejected` ).
    assert_message( reported = reported
                    expected = message-company_code_missing ).
  ENDMETHOD.

  METHOD given_unknown_company_then_rej.
    " ACT
    create_and_save( EXPORTING company_code = 'XX99'
                     IMPORTING failed       = DATA(failed)
                               reported     = DATA(reported) ).

    " ASSERT
    cl_abap_unit_assert=>assert_not_initial( act = failed-run
                                             msg = `A run in a company code that does not exist must be rejected` ).
    assert_message( reported = reported
                    expected = message-company_code_unknown ).
  ENDMETHOD.

  METHOD given_no_date_then_rejected.
    " ACT
    create_and_save( EXPORTING posting_date = VALUE #( )
                     IMPORTING failed       = DATA(failed)
                               reported     = DATA(reported) ).

    " ASSERT
    cl_abap_unit_assert=>assert_not_initial( act = failed-run
                                             msg = `A run without a posting date must be rejected` ).
    assert_message( reported = reported
                    expected = message-posting_date_missing ).
  ENDMETHOD.

  METHOD when_created_then_status_open.
    " ACT
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           CREATE FIELDS ( description companycode postingdate )
           WITH VALUE #( ( %cid        = 'RUN1'
                           description = 'Cutover'
                           companycode = ltd_master_data=>existing_company_code
                           postingdate = '20261231' ) )
           MAPPED DATA(mapped).

    READ ENTITIES OF zr_boemigrationrun
         ENTITY run
         FIELDS ( status )
         WITH VALUE #( ( %tky = mapped-run[ 1 ]-%tky ) )
         RESULT DATA(runs).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = runs[ 1 ]-status
                                        exp = zif_boe_migration=>run_status-open
                                        msg = `A new run starts in status open` ).
  ENDMETHOD.

ENDCLASS.


CLASS ltc_file_check IMPLEMENTATION.

  METHOD class_setup.
    lth_run_doubles=>create( ).
  ENDMETHOD.

  METHOD class_teardown.
    lth_run_doubles=>destroy( ).
  ENDMETHOD.

  METHOD setup.
    lth_run_doubles=>clear( ).

    run_check = NEW #( ).
    run_check->outcome = VALUE #(
      item_count  = 2
      error_count = 1
      items       = VALUE #( ( item   = VALUE #( row_number = 2 boe_number = '00123456' )
                               status = zif_boe_migration=>item_status-ready )
                             ( item     = VALUE #( row_number = 3 boe_number = '00123457' )
                               status   = zif_boe_migration=>item_status-has_errors
                               messages = VALUE #( ( row_number = 3
                                                     column     = zif_boe_migration=>column-due_date
                                                     severity   = zif_boe_migration=>severity-error
                                                     text       = 'Not a date' ) ) ) ) ).

    lcl_run_factory=>inject_master_data( NEW ltd_master_data( ) ).
    lcl_run_factory=>inject_run_check( run_check ).
  ENDMETHOD.

  METHOD teardown.
    ROLLBACK ENTITIES.
    lcl_run_factory=>inject_master_data( VALUE #( ) ).
    lcl_run_factory=>inject_run_check( VALUE #( ) ).
  ENDMETHOD.

  METHOD run_with_file.
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           CREATE FIELDS ( description companycode postingdate filename )
           WITH VALUE #( ( %cid        = 'RUN1'
                           description = 'Cutover'
                           companycode = ltd_master_data=>existing_company_code
                           postingdate = '20261231'
                           filename    = 'cheques.xlsx' ) )
           MAPPED DATA(mapped).

    result = VALUE #( %tky = mapped-run[ 1 ]-%tky ).
  ENDMETHOD.

  METHOD check_file.
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           EXECUTE checkfile FROM VALUE #( ( %tky = run-%tky ) )
           FAILED DATA(failed).

    result = xsdbool( failed-run IS NOT INITIAL ).
  ENDMETHOD.

  METHOD cheques_of.
    READ ENTITIES OF zr_boemigrationrun
         ENTITY run BY \_items
         ALL FIELDS WITH VALUE #( ( %tky = run-%tky ) )
         RESULT result.
  ENDMETHOD.

  METHOD given_file_then_cheques_stored.
    " ARRANGE
    DATA(run) = run_with_file( ).

    " ACT
    DATA(is_rejected) = check_file( run ).

    " ASSERT
    cl_abap_unit_assert=>assert_false( act = is_rejected
                                       msg = `The check of a readable file must not be rejected` ).
    DATA(cheques) = cheques_of( run ).
    cl_abap_unit_assert=>assert_equals( act = lines( cheques )
                                        exp = 2
                                        msg = `Every cheque of the file becomes a cheque of the run` ).
    cl_abap_unit_assert=>assert_true(
      act = xsdbool( line_exists( cheques[ rownumber  = 3
                                           boenumber  = '00123457'
                                           itemstatus = zif_boe_migration=>item_status-has_errors ] ) )
      msg = `A cheque keeps its row, its values and the status the check gave it` ).
  ENDMETHOD.

  METHOD given_error_then_message_kept.
    " ARRANGE
    DATA(run) = run_with_file( ).

    " ACT
    check_file( run ).

    " ASSERT
    DATA(cheques) = cheques_of( run ).
    READ ENTITIES OF zr_boemigrationrun
         ENTITY item BY \_messages
         ALL FIELDS WITH VALUE #( FOR cheque IN cheques
                                  ( %tky = cheque-%tky ) )
         RESULT DATA(messages).

    cl_abap_unit_assert=>assert_equals( act = lines( messages )
                                        exp = 1
                                        msg = `Only the cheque with a finding has a message` ).
    cl_abap_unit_assert=>assert_equals( act = messages[ 1 ]-messagetext
                                        exp = 'Not a date'
                                        msg = `The message keeps its text` ).
    cl_abap_unit_assert=>assert_equals( act = messages[ 1 ]-runuuid
                                        exp = run-runuuid
                                        msg = `A message knows its run: the run is its lock master` ).
  ENDMETHOD.

  METHOD given_file_then_counted.
    " ARRANGE
    DATA(run) = run_with_file( ).

    " ACT
    check_file( run ).

    " ASSERT
    READ ENTITIES OF zr_boemigrationrun
         ENTITY run
         FIELDS ( itemcount errorcount )
         WITH VALUE #( ( %tky = run-%tky ) )
         RESULT DATA(runs).

    cl_abap_unit_assert=>assert_equals( act = runs[ 1 ]-itemcount
                                        exp = 2
                                        msg = `The run counts the cheques of its file` ).
    cl_abap_unit_assert=>assert_equals( act = runs[ 1 ]-errorcount
                                        exp = 1
                                        msg = `The run counts the cheques with errors` ).
  ENDMETHOD.

  METHOD given_unusable_file_then_fails.
    " ARRANGE
    run_check->rejects_file = abap_true.
    DATA(run) = run_with_file( ).

    " ACT
    DATA(is_rejected) = check_file( run ).

    " ASSERT
    cl_abap_unit_assert=>assert_true( act = is_rejected
                                      msg = `The check of an unusable file must be rejected` ).
    cl_abap_unit_assert=>assert_initial( act = cheques_of( run )
                                         msg = `An unusable file leaves no cheques` ).
  ENDMETHOD.

  METHOD when_checked_twice_then_once.
    " ARRANGE
    DATA(run) = run_with_file( ).
    check_file( run ).

    " ACT
    check_file( run ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = lines( cheques_of( run ) )
                                        exp = 2
                                        msg = `A second check replaces the cheques of the first` ).
  ENDMETHOD.

  METHOD when_file_changes_then_no_cheq.
    " ARRANGE
    DATA(run) = run_with_file( ).
    check_file( run ).

    " ACT
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           UPDATE FIELDS ( filecontent filename )
           WITH VALUE #( ( %tky        = run-%tky
                           filecontent = CONV #( '504B0304' )
                           filename    = 'other.xlsx' ) ).

    " ASSERT
    cl_abap_unit_assert=>assert_initial( act = cheques_of( run )
                                         msg = `Cheques of a file that was replaced say nothing about the new file` ).
  ENDMETHOD.

ENDCLASS.


CLASS ltc_migration IMPLEMENTATION.

  METHOD class_setup.
    lth_run_doubles=>create( ).
  ENDMETHOD.

  METHOD class_teardown.
    lth_run_doubles=>destroy( ).
  ENDMETHOD.

  METHOD setup.
    lth_run_doubles=>clear( ).

    job_scheduler = NEW #( ).
    lcl_run_factory=>inject_job_scheduler( job_scheduler ).

    run = VALUE #( run_uuid     = run_uuid
                   description  = 'Cutover'
                   company_code = ltd_master_data=>existing_company_code
                   posting_date = '20261231'
                   status       = zif_boe_migration=>run_status-open
                   file_name    = 'cheques.xlsx'
                   item_count   = 2 ).
  ENDMETHOD.

  METHOD teardown.
    ROLLBACK ENTITIES.
    lcl_run_factory=>inject_job_scheduler( VALUE #( ) ).
  ENDMETHOD.

  METHOD given_run.
    DATA cheques TYPE lth_run_doubles=>cheques.

    LOOP AT statuses INTO DATA(status).
      DATA(position) = sy-tabix.
      INSERT VALUE #( item_uuid   = |{ position WIDTH = 32 ALIGN = RIGHT PAD = '0' }|
                      run_uuid    = run_uuid
                      row_number  = position
                      item_status = status ) INTO TABLE cheques.
    ENDLOOP.

    lth_run_doubles=>given( runs    = VALUE #( ( run ) )
                            cheques = cheques ).
  ENDMETHOD.

  METHOD migrate.
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           EXECUTE migrate FROM VALUE #( ( %is_draft = if_abap_behv=>mk-off
                                           runuuid   = run_uuid ) )
           FAILED DATA(failed).

    result = xsdbool( failed-run IS NOT INITIAL ).
  ENDMETHOD.

  METHOD status_after.
    run-status = zif_boe_migration=>run_status-in_process.
    given_run( statuses ).

    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           EXECUTE finishprocessing FROM VALUE #( ( %is_draft = if_abap_behv=>mk-off
                                                    runuuid   = run_uuid ) ).

    result = run_status( ).
  ENDMETHOD.

  METHOD run_status.
    READ ENTITIES OF zr_boemigrationrun
         ENTITY run
         FIELDS ( status )
         WITH VALUE #( ( %is_draft = if_abap_behv=>mk-off
                         runuuid   = run_uuid ) )
         RESULT DATA(runs).

    result = runs[ 1 ]-status.
  ENDMETHOD.

  METHOD given_checked_file_then_queued.
    " ARRANGE
    given_run( ).

    " ACT
    DATA(is_rejected) = migrate( ).

    " ASSERT
    cl_abap_unit_assert=>assert_false( act = is_rejected
                                       msg = `A checked file without errors can be migrated` ).
    cl_abap_unit_assert=>assert_equals( act = run_status( )
                                        exp = zif_boe_migration=>run_status-queued
                                        msg = `The run waits for its job` ).
  ENDMETHOD.

  METHOD given_file_error_then_rejected.
    " ARRANGE
    run-error_count = 1.
    given_run( ).

    " ACT
    DATA(is_rejected) = migrate( ).

    " ASSERT
    cl_abap_unit_assert=>assert_true( act = is_rejected
                                      msg = `A file with an error is corrected before anything is posted` ).
  ENDMETHOD.

  METHOD given_no_cheque_then_rejected.
    " ARRANGE
    run-item_count = 0.
    given_run( ).

    " ACT
    DATA(is_rejected) = migrate( ).

    " ASSERT
    cl_abap_unit_assert=>assert_true( act = is_rejected
                                      msg = `A file that was not checked has no cheques to migrate` ).
  ENDMETHOD.

  METHOD given_completed_then_rejected.
    " ARRANGE
    run-status = zif_boe_migration=>run_status-completed.
    given_run( ).

    " ACT
    DATA(is_rejected) = migrate( ).

    " ASSERT
    cl_abap_unit_assert=>assert_true( act = is_rejected
                                      msg = `Nothing is left to migrate in a completed run` ).
  ENDMETHOD.

  METHOD given_active_job_then_rejected.
    " ARRANGE
    run-status   = zif_boe_migration=>run_status-in_process.
    run-job_name = ltd_job_scheduler=>job_name.
    given_run( ).
    job_scheduler->has_active_job = abap_true.

    " ACT
    DATA(is_rejected) = migrate( ).

    " ASSERT
    cl_abap_unit_assert=>assert_true( act = is_rejected
                                      msg = `A second job must not start next to a running one` ).
  ENDMETHOD.

  METHOD given_lost_job_then_queued.
    " ARRANGE
    run-status   = zif_boe_migration=>run_status-in_process.
    run-job_name = ltd_job_scheduler=>job_name.
    given_run( ).
    job_scheduler->has_active_job = abap_false.

    " ACT
    DATA(is_rejected) = migrate( ).

    " ASSERT
    cl_abap_unit_assert=>assert_false( act = is_rejected
                                       msg = `A run whose job broke off can be taken up again` ).
  ENDMETHOD.

  METHOD when_saved_then_job_scheduled.
    " ARRANGE
    given_run( ).
    migrate( ).
    cl_abap_unit_assert=>assert_initial( act = job_scheduler->scheduled_runs
                                         msg = `A request that is not saved must not leave a job behind` ).

    " ACT
    COMMIT ENTITIES.

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = job_scheduler->scheduled_runs
                                        exp = VALUE ltd_job_scheduler=>run_keys( ( run_uuid ) )
                                        msg = `The save schedules one job for the run` ).
    SELECT SINGLE FROM zr_boemigrationrun
      FIELDS jobname
      WHERE runuuid = @run_uuid
      INTO @DATA(job_name).
    cl_abap_unit_assert=>assert_equals( act = job_name
                                        exp = ltd_job_scheduler=>job_name
                                        msg = `The run knows its job` ).
  ENDMETHOD.

  METHOD given_documents_then_no_change.
    " ARRANGE
    run-status = zif_boe_migration=>run_status-completed_with_errors.
    given_run( ).

    " ACT
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           UPDATE FIELDS ( description )
           WITH VALUE #( ( %is_draft   = if_abap_behv=>mk-off
                           runuuid     = run_uuid
                           description = 'Other' ) )
           FAILED DATA(update_failed).
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           DELETE FROM VALUE #( ( %is_draft = if_abap_behv=>mk-off
                                  runuuid   = run_uuid ) )
           FAILED DATA(delete_failed).

    " ASSERT
    cl_abap_unit_assert=>assert_not_initial( act = update_failed-run
                                             msg = `A run with documents must not be changed` ).
    cl_abap_unit_assert=>assert_not_initial( act = delete_failed-run
                                             msg = `A run with documents must not be deleted` ).
  ENDMETHOD.

  METHOD given_queued_then_started.
    " ARRANGE
    run-status = zif_boe_migration=>run_status-queued.
    given_run( ).

    " ACT
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           EXECUTE startprocessing FROM VALUE #( ( %is_draft = if_abap_behv=>mk-off
                                                   runuuid   = run_uuid ) )
           FAILED DATA(failed).

    " ASSERT
    cl_abap_unit_assert=>assert_initial( act = failed-run
                                         msg = `The job must get the run that waits for it` ).
    cl_abap_unit_assert=>assert_equals( act = run_status( )
                                        exp = zif_boe_migration=>run_status-in_process
                                        msg = `The run shows that the job has started` ).
  ENDMETHOD.

  METHOD given_started_then_not_again.
    " ARRANGE
    run-status = zif_boe_migration=>run_status-in_process.
    given_run( ).

    " ACT
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           EXECUTE startprocessing FROM VALUE #( ( %is_draft = if_abap_behv=>mk-off
                                                   runuuid   = run_uuid ) )
           FAILED DATA(failed).

    " ASSERT
    cl_abap_unit_assert=>assert_not_initial( act = failed-run
                                             msg = `A second job must not get a run that is being processed` ).
  ENDMETHOD.

  METHOD given_all_migrated_then_done.
    " ACT
    DATA(status) = status_after( VALUE #( ( zif_boe_migration=>item_status-migrated )
                                          ( zif_boe_migration=>item_status-migrated ) ) ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = status
                                        exp = zif_boe_migration=>run_status-completed
                                        msg = `A run is completed when every cheque is migrated` ).
  ENDMETHOD.

  METHOD given_some_failed_then_errors.
    " ACT
    DATA(status) = status_after( VALUE #( ( zif_boe_migration=>item_status-migrated )
                                          ( zif_boe_migration=>item_status-failed ) ) ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = status
                                        exp = zif_boe_migration=>run_status-completed_with_errors
                                        msg = `A run with documents and failed cheques waits for another attempt` ).
  ENDMETHOD.

  METHOD given_none_migrated_then_open.
    " ACT
    DATA(status) = status_after( VALUE #( ( zif_boe_migration=>item_status-failed )
                                          ( zif_boe_migration=>item_status-failed ) ) ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = status
                                        exp = zif_boe_migration=>run_status-open
                                        msg = `Without a document the file can still be replaced` ).
  ENDMETHOD.

  METHOD given_doubt_then_not_open.
    " ACT
    DATA(status) = status_after( VALUE #( ( zif_boe_migration=>item_status-in_process )
                                          ( zif_boe_migration=>item_status-failed ) ) ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = status
                                        exp = zif_boe_migration=>run_status-completed_with_errors
                                        msg = `A cheque that may have a document must not disappear with a new file` ).
  ENDMETHOD.

  METHOD given_result_then_on_cheque.
    " ARRANGE
    lth_run_doubles=>given( runs    = VALUE #( ( run ) )
                            cheques = VALUE #( ( item_uuid = cheque_uuid run_uuid = run_uuid ) ) ).

    " ACT
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY item
           EXECUTE recordresult
           FROM VALUE #( ( %is_draft = if_abap_behv=>mk-off
                           itemuuid  = cheque_uuid
                           %param    = VALUE #( itemstatus         = zif_boe_migration=>item_status-migrated
                                                accountingdocument = '1400000001'
                                                fiscalyear         = '2026' ) ) )
           FAILED DATA(failed).

    " ASSERT
    cl_abap_unit_assert=>assert_initial( act = failed-item
                                         msg = `The job must be able to report an outcome` ).
    READ ENTITIES OF zr_boemigrationrun
         ENTITY item
         FIELDS ( itemstatus accountingdocument fiscalyear )
         WITH VALUE #( ( %is_draft = if_abap_behv=>mk-off
                         itemuuid  = cheque_uuid ) )
         RESULT DATA(cheques).
    cl_abap_unit_assert=>assert_equals( act = cheques[ 1 ]-itemstatus
                                        exp = zif_boe_migration=>item_status-migrated
                                        msg = `The cheque gets the status of its outcome` ).
    cl_abap_unit_assert=>assert_equals( act = cheques[ 1 ]-accountingdocument
                                        exp = '1400000001'
                                        msg = `The cheque gets its document` ).
  ENDMETHOD.

  METHOD given_result_then_old_msg_gone.
    " ARRANGE - a warning of the file check and a message of an earlier posting
    lth_run_doubles=>given( runs     = VALUE #( ( run ) )
                            cheques  = VALUE #( ( item_uuid = cheque_uuid run_uuid = run_uuid ) )
                            messages = VALUE #( item_uuid = cheque_uuid
                                                run_uuid  = run_uuid
                                                ( message_uuid = '000000000000000000000000000000B1'
                                                  column_name  = zif_boe_migration=>column-drawee_bank )
                                                ( message_uuid = '000000000000000000000000000000B2' ) ) ).

    " ACT
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY item
           EXECUTE recordresult
           FROM VALUE #( ( %is_draft = if_abap_behv=>mk-off
                           itemuuid  = cheque_uuid
                           %param    = VALUE #( itemstatus = zif_boe_migration=>item_status-in_process ) ) ).

    " ASSERT
    READ ENTITIES OF zr_boemigrationrun
         ENTITY item BY \_messages
         FIELDS ( columnname )
         WITH VALUE #( ( %is_draft = if_abap_behv=>mk-off
                         itemuuid  = cheque_uuid ) )
         RESULT DATA(messages).
    cl_abap_unit_assert=>assert_equals( act = lines( messages )
                                        exp = 1
                                        msg = `A new attempt starts without the messages of the last one` ).
    cl_abap_unit_assert=>assert_equals( act = messages[ 1 ]-columnname
                                        exp = zif_boe_migration=>column-drawee_bank
                                        msg = `What the check of the file said stays` ).
  ENDMETHOD.

ENDCLASS.
