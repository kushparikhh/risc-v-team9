module branch_predictor #(
    parameter ENTRIES = 16
)(
    input  logic         clk,
    input  logic         rst, 

    //predict (Fetch)
    /* verilator lint_off UNUSED */
    input  logic [31:0] pc_f,
    output logic        predict_taken,
    output logic [31:0] predict_target,

    //update (Execute)
    input  logic        update_en,
    input  logic [31:0] pc_e,
    input  logic        taken_e,
    input  logic [31:0] target_e
    /* verilator lint_on UNUSED */
);

    logic                valid   [ENTRIES]; 
    logic [25:0]         tag     [ENTRIES];
    logic [31:0]         target  [ENTRIES];
    logic [1:0]          counter [ENTRIES];

    logic [3:0]          idx_f, idx_e;
    logic [25:0]         tag_f, tag_e;

    assign idx_f = pc_f[5:2];
    assign tag_f = pc_f[31:6];
    assign idx_e = pc_e[5:2];
    assign tag_e = pc_e[31:6];

    always_ff @(posedge clk, posedge rst) begin
        if (rst) begin
            for (int i = 0; i < ENTRIES; i++) begin 
                valid[i] <= 0;
                counter[i] <= 2'b01;
            end
        end
        else if (update_en) begin 
            valid[idx_e]  <= 1;
            tag[idx_e]    <= tag_e;
            target[idx_e] <= target_e;
            if (taken_e && counter[idx_e] != 2'b11) 
                counter[idx_e] <= counter[idx_e] + 1;
            else if (!taken_e && counter[idx_e] != 2'b00)
                counter[idx_e] <= counter[idx_e] - 1;
        end
    end

    logic hit_f;
    assign hit_f = valid[idx_f] && (tag[idx_f] == tag_f);
    assign predict_taken  = hit_f && counter[idx_f][1];
    assign predict_target = target[idx_f];

endmodule
