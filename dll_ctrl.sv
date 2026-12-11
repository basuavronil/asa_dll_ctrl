// DLL controller: operating mode, StartTDD timer and Light Sleep handshake (5.4, 5.7).
// Simplified: one PTB tic = one clock cycle (TIC_DIV clocks per tic if different).
module dll_ctrl
  import dll_pkg::*;
#(
  parameter int ARM_DELAY = 8,        // clocks between StartTDD and the first scheduled slot
  parameter int LS_MIN    = 25000,    // shortest sleep that is accepted (tics)
  parameter int TIC_DIV   = 1
) (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        is_root,
  input  logic        tdd_start,
  // Light Sleep events from the OAM receiver
  input  logic        ls_evt_valid,
  input  logic [6:0]  ls_evt_cmd,
  input  logic [39:0] ls_evt_data,
  input  logic [4:0]  ls_evt_node,
  input  logic        ls_allow,           // local node agrees to sleep
  // root host side
  input  logic        host_ls_arm,        // start waiting for confirms from the nodes in the mask
  input  logic [31:0] host_ls_mask,
  input  logic        host_ls_go,         // root enters sleep itself
  input  logic [31:0] host_ls_dur,
  output logic        ls_all_conf,
  output logic        ls_denied,
  // outputs
  output logic        mode_run,
  output logic        map_init,
  output logic        in_sleep,
  output logic [47:0] ptb_time,
  output logic        ctl_resp_valid,
  output logic [47:0] ctl_resp_cad,
  input  logic        ctl_resp_ready
);
  typedef enum logic [1:0] { M_CFG, M_ARMED, M_NORMAL, M_SLEEP } mode_e;
  mode_e mode;
  logic [15:0] arm_cnt;
  logic [31:0] alarm;
  logic [31:0] armed_dur;
  logic        armed_v;
  logic [31:0] pend;
  logic        root_armed;
  logic [15:0] div;

  logic tic;
  assign tic = (div == 16'(TIC_DIV - 1));
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin div <= '0; ptb_time <= '0; end
    else begin
      div <= tic ? 16'd0 : div + 16'd1;
      if (tic) ptb_time <= ptb_time + 48'd1;
    end
  end

  assign mode_run = (mode == M_CFG) || (mode == M_NORMAL);
  assign in_sleep = (mode == M_SLEEP);
  assign map_init = (mode == M_ARMED) && (arm_cnt == 16'd0);

  logic [31:0] dur_evt;
  assign dur_evt = ls_evt_data[31:0] >> 0;
  localparam int WAKE_OVERHEAD = PH1G_TIME + PHSGX_TIME;

  assign ls_all_conf = root_armed && (pend == 32'd0) && !ls_denied;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mode <= M_CFG; arm_cnt <= '0; alarm <= '0; armed_dur <= '0; armed_v <= 1'b0; pend <= '0;
      root_armed <= 1'b0; ls_denied <= 1'b0; ctl_resp_valid <= 1'b0; ctl_resp_cad <= '0;
    end else begin
      if (ctl_resp_valid && ctl_resp_ready) ctl_resp_valid <= 1'b0;

      if (tdd_start && (mode == M_CFG)) begin mode <= M_ARMED; arm_cnt <= 16'(ARM_DELAY); end
      if (mode == M_ARMED) begin
        if (arm_cnt == 16'd0) mode <= M_NORMAL; else arm_cnt <= arm_cnt - 16'd1;
      end

      if (host_ls_arm) begin pend <= host_ls_mask; root_armed <= 1'b1; ls_denied <= 1'b0; end

      if (ls_evt_valid) begin
        case (ls_evt_cmd)
          CMD_LSANNOUNCE: if (!is_root && !ctl_resp_valid) begin
            ctl_resp_valid <= 1'b1;
            if (dur_evt > 32'(LS_MIN) && ls_allow) begin
              ctl_resp_cad <= mk_cad(CMD_LSCONFIRM, 3'd0, 6'd0, 15'd0, 16'd0);
              armed_dur <= dur_evt; armed_v <= 1'b1;
            end else ctl_resp_cad <= mk_cad(CMD_LSDENY, 3'd0, 6'd0, 15'd0, 16'd0);
          end
          CMD_LSCONFIRM: if (is_root) pend[ls_evt_node] <= 1'b0;
          CMD_LSDENY:    if (is_root) ls_denied <= 1'b1;
          CMD_LSSLEEP: if (!is_root && armed_v && mode == M_NORMAL) begin
            mode <= M_SLEEP; alarm <= armed_dur - 32'(WAKE_OVERHEAD); armed_v <= 1'b0;
          end
          default: ;
        endcase
      end
      if (host_ls_go && is_root && mode == M_NORMAL && host_ls_dur > 32'(WAKE_OVERHEAD)) begin
        mode <= M_SLEEP; alarm <= host_ls_dur - 32'(WAKE_OVERHEAD); root_armed <= 1'b0;
      end
      if (mode == M_SLEEP && tic) begin
        if (alarm == 32'd0) begin mode <= M_ARMED; arm_cnt <= 16'(ARM_DELAY); end
        else alarm <= alarm - 32'd1;
      end
    end
  end
  logic unused_ok;
  assign unused_ok = &{1'b0, ls_evt_data[39:32]};
endmodule
