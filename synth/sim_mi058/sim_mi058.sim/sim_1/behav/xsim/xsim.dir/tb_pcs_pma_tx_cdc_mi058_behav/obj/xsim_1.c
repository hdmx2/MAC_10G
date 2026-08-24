/**********************************************************************/
/*   ____  ____                                                       */
/*  /   /\/   /                                                       */
/* /___/  \  /                                                        */
/* \   \   \/                                                         */
/*  \   \        Copyright (c) 2003-2020 Xilinx, Inc.                 */
/*  /   /        All Right Reserved.                                  */
/* /---/   /\                                                         */
/* \   \  /  \                                                        */
/*  \___\/\___\                                                       */
/**********************************************************************/

#if defined(_WIN32)
 #include "stdio.h"
 #define IKI_DLLESPEC __declspec(dllimport)
#else
 #define IKI_DLLESPEC
#endif
#include "iki.h"
#include <string.h>
#include <math.h>
#ifdef __GNUC__
#include <stdlib.h>
#else
#include <malloc.h>
#define alloca _alloca
#endif
/**********************************************************************/
/*   ____  ____                                                       */
/*  /   /\/   /                                                       */
/* /___/  \  /                                                        */
/* \   \   \/                                                         */
/*  \   \        Copyright (c) 2003-2020 Xilinx, Inc.                 */
/*  /   /        All Right Reserved.                                  */
/* /---/   /\                                                         */
/* \   \  /  \                                                        */
/*  \___\/\___\                                                       */
/**********************************************************************/

#if defined(_WIN32)
 #include "stdio.h"
 #define IKI_DLLESPEC __declspec(dllimport)
#else
 #define IKI_DLLESPEC
#endif
#include "iki.h"
#include <string.h>
#include <math.h>
#ifdef __GNUC__
#include <stdlib.h>
#else
#include <malloc.h>
#define alloca _alloca
#endif
typedef void (*funcp)(char *, char *);
extern int main(int, char**);
IKI_DLLESPEC extern void execute_38(char*, char *);
IKI_DLLESPEC extern void execute_39(char*, char *);
IKI_DLLESPEC extern void execute_40(char*, char *);
IKI_DLLESPEC extern void execute_41(char*, char *);
IKI_DLLESPEC extern void execute_48(char*, char *);
IKI_DLLESPEC extern void execute_50(char*, char *);
IKI_DLLESPEC extern void execute_51(char*, char *);
IKI_DLLESPEC extern void execute_131(char*, char *);
IKI_DLLESPEC extern void execute_132(char*, char *);
IKI_DLLESPEC extern void execute_133(char*, char *);
IKI_DLLESPEC extern void execute_134(char*, char *);
IKI_DLLESPEC extern void execute_135(char*, char *);
IKI_DLLESPEC extern void execute_136(char*, char *);
IKI_DLLESPEC extern void execute_137(char*, char *);
IKI_DLLESPEC extern void execute_5(char*, char *);
IKI_DLLESPEC extern void execute_6(char*, char *);
IKI_DLLESPEC extern void execute_7(char*, char *);
IKI_DLLESPEC extern void execute_28(char*, char *);
IKI_DLLESPEC extern void execute_29(char*, char *);
IKI_DLLESPEC extern void execute_30(char*, char *);
IKI_DLLESPEC extern void execute_32(char*, char *);
IKI_DLLESPEC extern void execute_33(char*, char *);
IKI_DLLESPEC extern void execute_35(char*, char *);
IKI_DLLESPEC extern void execute_36(char*, char *);
IKI_DLLESPEC extern void execute_37(char*, char *);
IKI_DLLESPEC extern void execute_57(char*, char *);
IKI_DLLESPEC extern void execute_58(char*, char *);
IKI_DLLESPEC extern void execute_97(char*, char *);
IKI_DLLESPEC extern void execute_98(char*, char *);
IKI_DLLESPEC extern void vlog_simple_process_execute_0_fast_for_reg(char*, char*, char*);
IKI_DLLESPEC extern void execute_101(char*, char *);
IKI_DLLESPEC extern void execute_102(char*, char *);
IKI_DLLESPEC extern void execute_103(char*, char *);
IKI_DLLESPEC extern void execute_104(char*, char *);
IKI_DLLESPEC extern void execute_107(char*, char *);
IKI_DLLESPEC extern void svlog_sampling_process_execute(char*, char*, char*);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_6(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_7(char*, char *);
IKI_DLLESPEC extern void vlog_sv_sequence_execute_0 (char*, char*, char*);
IKI_DLLESPEC extern void assertion_action_m_7d8051f1_4147ba51_2(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_5(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_9(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_10(char*, char *);
IKI_DLLESPEC extern void assertion_action_m_7d8051f1_4147ba51_3(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_8(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_12(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_13(char*, char *);
IKI_DLLESPEC extern void assertion_action_m_7d8051f1_4147ba51_4(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_11(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_15(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_16(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_17(char*, char *);
IKI_DLLESPEC extern void assertion_action_m_7d8051f1_4147ba51_5(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_7d8051f1_4147ba51_14(char*, char *);
IKI_DLLESPEC extern void execute_129(char*, char *);
IKI_DLLESPEC extern void execute_130(char*, char *);
IKI_DLLESPEC extern void execute_9(char*, char *);
IKI_DLLESPEC extern void execute_10(char*, char *);
IKI_DLLESPEC extern void execute_11(char*, char *);
IKI_DLLESPEC extern void execute_12(char*, char *);
IKI_DLLESPEC extern void execute_13(char*, char *);
IKI_DLLESPEC extern void execute_14(char*, char *);
IKI_DLLESPEC extern void execute_16(char*, char *);
IKI_DLLESPEC extern void execute_59(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_44918f2f_e3094eca_2(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_44918f2f_e3094eca_3(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_44918f2f_e3094eca_4(char*, char *);
IKI_DLLESPEC extern void assertion_action_m_44918f2f_e3094eca_1(char*, char *);
IKI_DLLESPEC extern void sequence_expr_m_44918f2f_e3094eca_1(char*, char *);
IKI_DLLESPEC extern void execute_53(char*, char *);
IKI_DLLESPEC extern void execute_54(char*, char *);
IKI_DLLESPEC extern void execute_55(char*, char *);
IKI_DLLESPEC extern void execute_56(char*, char *);
IKI_DLLESPEC extern void execute_138(char*, char *);
IKI_DLLESPEC extern void execute_139(char*, char *);
IKI_DLLESPEC extern void execute_140(char*, char *);
IKI_DLLESPEC extern void execute_141(char*, char *);
IKI_DLLESPEC extern void execute_142(char*, char *);
IKI_DLLESPEC extern void execute_143(char*, char *);
IKI_DLLESPEC extern void vlog_transfunc_eventcallback(char*, char*, unsigned, unsigned, unsigned, char *);
IKI_DLLESPEC extern void transaction_0(char*, char*, unsigned, unsigned, unsigned);
IKI_DLLESPEC extern void transaction_7(char*, char*, unsigned, unsigned, unsigned);
IKI_DLLESPEC extern void transaction_11(char*, char*, unsigned, unsigned, unsigned);
funcp funcTab[83] = {(funcp)execute_38, (funcp)execute_39, (funcp)execute_40, (funcp)execute_41, (funcp)execute_48, (funcp)execute_50, (funcp)execute_51, (funcp)execute_131, (funcp)execute_132, (funcp)execute_133, (funcp)execute_134, (funcp)execute_135, (funcp)execute_136, (funcp)execute_137, (funcp)execute_5, (funcp)execute_6, (funcp)execute_7, (funcp)execute_28, (funcp)execute_29, (funcp)execute_30, (funcp)execute_32, (funcp)execute_33, (funcp)execute_35, (funcp)execute_36, (funcp)execute_37, (funcp)execute_57, (funcp)execute_58, (funcp)execute_97, (funcp)execute_98, (funcp)vlog_simple_process_execute_0_fast_for_reg, (funcp)execute_101, (funcp)execute_102, (funcp)execute_103, (funcp)execute_104, (funcp)execute_107, (funcp)svlog_sampling_process_execute, (funcp)sequence_expr_m_7d8051f1_4147ba51_6, (funcp)sequence_expr_m_7d8051f1_4147ba51_7, (funcp)vlog_sv_sequence_execute_0 , (funcp)assertion_action_m_7d8051f1_4147ba51_2, (funcp)sequence_expr_m_7d8051f1_4147ba51_5, (funcp)sequence_expr_m_7d8051f1_4147ba51_9, (funcp)sequence_expr_m_7d8051f1_4147ba51_10, (funcp)assertion_action_m_7d8051f1_4147ba51_3, (funcp)sequence_expr_m_7d8051f1_4147ba51_8, (funcp)sequence_expr_m_7d8051f1_4147ba51_12, (funcp)sequence_expr_m_7d8051f1_4147ba51_13, (funcp)assertion_action_m_7d8051f1_4147ba51_4, (funcp)sequence_expr_m_7d8051f1_4147ba51_11, (funcp)sequence_expr_m_7d8051f1_4147ba51_15, (funcp)sequence_expr_m_7d8051f1_4147ba51_16, (funcp)sequence_expr_m_7d8051f1_4147ba51_17, (funcp)assertion_action_m_7d8051f1_4147ba51_5, (funcp)sequence_expr_m_7d8051f1_4147ba51_14, (funcp)execute_129, (funcp)execute_130, (funcp)execute_9, (funcp)execute_10, (funcp)execute_11, (funcp)execute_12, (funcp)execute_13, (funcp)execute_14, (funcp)execute_16, (funcp)execute_59, (funcp)sequence_expr_m_44918f2f_e3094eca_2, (funcp)sequence_expr_m_44918f2f_e3094eca_3, (funcp)sequence_expr_m_44918f2f_e3094eca_4, (funcp)assertion_action_m_44918f2f_e3094eca_1, (funcp)sequence_expr_m_44918f2f_e3094eca_1, (funcp)execute_53, (funcp)execute_54, (funcp)execute_55, (funcp)execute_56, (funcp)execute_138, (funcp)execute_139, (funcp)execute_140, (funcp)execute_141, (funcp)execute_142, (funcp)execute_143, (funcp)vlog_transfunc_eventcallback, (funcp)transaction_0, (funcp)transaction_7, (funcp)transaction_11};
const int NumRelocateId= 83;

void relocate(char *dp)
{
	iki_relocate(dp, "xsim.dir/tb_pcs_pma_tx_cdc_mi058_behav/xsim.reloc",  (void **)funcTab, 83);

	/*Populate the transaction function pointer field in the whole net structure */
}

void sensitize(char *dp)
{
	iki_sensitize(dp, "xsim.dir/tb_pcs_pma_tx_cdc_mi058_behav/xsim.reloc");
}

void simulate(char *dp)
{
		iki_schedule_processes_at_time_zero(dp, "xsim.dir/tb_pcs_pma_tx_cdc_mi058_behav/xsim.reloc");
	// Initialize Verilog nets in mixed simulation, for the cases when the value at time 0 should be propagated from the mixed language Vhdl net
	iki_execute_processes();

	// Schedule resolution functions for the multiply driven Verilog nets that have strength
	// Schedule transaction functions for the singly driven Verilog nets that have strength

}
#include "iki_bridge.h"
void relocate(char *);

void sensitize(char *);

void simulate(char *);

extern SYSTEMCLIB_IMP_DLLSPEC void local_register_implicit_channel(int, char*);
extern SYSTEMCLIB_IMP_DLLSPEC int xsim_argc_copy ;
extern SYSTEMCLIB_IMP_DLLSPEC char** xsim_argv_copy ;

int main(int argc, char **argv)
{
    iki_heap_initialize("ms", "isimmm", 0, 2147483648) ;
    iki_set_sv_type_file_path_name("xsim.dir/tb_pcs_pma_tx_cdc_mi058_behav/xsim.svtype");
    iki_set_crvs_dump_file_path_name("xsim.dir/tb_pcs_pma_tx_cdc_mi058_behav/xsim.crvsdump");
    void* design_handle = iki_create_design("xsim.dir/tb_pcs_pma_tx_cdc_mi058_behav/xsim.mem", (void *)relocate, (void *)sensitize, (void *)simulate, (void*)0, 0, isimBridge_getWdbWriter(), 0, argc, argv);
     iki_set_rc_trial_count(100);
    (void) design_handle;
    return iki_simulate_design();
}
